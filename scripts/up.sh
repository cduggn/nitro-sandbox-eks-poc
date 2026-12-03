#!/usr/bin/env bash
# Creates the cluster and one sandbox node from the AMI built by ami/build.sh.
# Billing starts here: EKS control plane plus one EC2 node, until scripts/down.sh runs.
source "$(dirname "$0")/lib.sh"
need aws eksctl kubectl

[ -s "$STATE_DIR/ami-id" ] || die "no AMI recorded; run ami/build.sh first"
AMI_ID="$(cat "$STATE_DIR/ami-id")"
aws ec2 describe-images --image-ids "$AMI_ID" --query 'Images[0].State' --output text | grep -qx available \
  || die "AMI $AMI_ID is not available in $REGION"

RENDERED="$ROOT/cluster/cluster.rendered.yaml"
sed -e "s|@CLUSTER_NAME@|$CLUSTER_NAME|g" -e "s|@REGION@|$REGION|g" \
    -e "s|@K8S_VERSION@|$K8S_VERSION|g" -e "s|@PROJECT_TAG@|$PROJECT_TAG|g" \
    -e "s|@INSTANCE_TYPE@|$INSTANCE_TYPE|g" -e "s|@AMI_ID@|$AMI_ID|g" \
    "$ROOT/cluster/cluster.yaml.tmpl" > "$RENDERED"
! grep -q '@[A-Z_]*@' "$RENDERED" || die "unfilled placeholder in $RENDERED"

if [ "${1:-}" = "--dry-run" ]; then
  eksctl create cluster -f "$RENDERED" --dry-run
  exit 0
fi

confirm "Create cluster $CLUSTER_NAME in $REGION? Billing runs until scripts/down.sh."
date -u +%Y-%m-%dT%H:%M:%SZ > "$STATE_DIR/up-since"

eksctl create cluster -f "$RENDERED"
kubectl apply -f "$ROOT/k8s/runtimeclasses.yaml"

echo "== nodes (NITRO-SANDBOX must be true)"
kubectl get nodes -L eks.amazonaws.com/nitro-sandbox
echo "== sandbox slots advertised by the node"
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.allocatable.eks\.amazonaws\.com/nitro-sandbox}{"\n"}{end}'
echo "Cluster is up. Run scripts/test.sh, then scripts/down.sh."

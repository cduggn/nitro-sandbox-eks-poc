#!/usr/bin/env bash
# Runs the POC checks against a live cluster. Usage: scripts/test.sh [density-replicas]
source "$(dirname "$0")/lib.sh"
need kubectl

REPLICAS="${1:-20}"

ready_seconds() {
  kubectl get pod "$1" -o json | jq -r '
    (.metadata.creationTimestamp | fromdateiso8601) as $created
    | (.status.conditions[] | select(.type == "Ready") | .lastTransitionTime | fromdateiso8601) as $ready
    | $ready - $created'
}

echo "== 1. start an ordinary pod and two sandboxed pods"
kubectl delete -f "$ROOT/k8s/tests/pods.yaml" --ignore-not-found --wait
kubectl apply -f "$ROOT/k8s/tests/pods.yaml"
kubectl wait --for=condition=Ready pod/plain pod/sandboxed pod/sandboxed-offline --timeout=180s

echo "== 2. kernel seen by each pod (sandboxed must differ from the node)"
echo "node:      $(kubectl get nodes -o jsonpath='{.items[0].status.nodeInfo.kernelVersion}')"
echo "plain:     $(kubectl exec plain -- uname -r)"
echo "sandboxed: $(kubectl exec sandboxed -- uname -r)"

echo "== 3. seconds from created to Ready (one-second resolution)"
for pod in plain sandboxed sandboxed-offline; do echo "$pod: $(ready_seconds "$pod")"; done

echo "== 4. instance metadata from inside each pod"
for pod in plain sandboxed; do
  echo "$pod: $(kubectl exec "$pod" -- wget -q -T 3 -O - http://169.254.169.254/latest/meta-data/ 2>&1 | tr '\n' ' ' | cut -c1-120)"
done

echo "== 5. network-isolated pod has no route out (both commands should fail)"
kubectl exec sandboxed-offline -- nslookup -timeout=3 amazon.com 2>&1 | tail -1 || true
kubectl exec sandboxed-offline -- ip addr 2>&1 | grep -c 'inet ' || true

echo "== 6. density: ask for $REPLICAS sandboxes on one node"
kubectl apply -f "$ROOT/k8s/tests/density.yaml"
kubectl scale deployment/density --replicas="$REPLICAS"
kubectl rollout status deployment/density --timeout=180s || true
echo "running: $(kubectl get pods -l app=density --field-selector=status.phase=Running --no-headers | wc -l | tr -d ' ')"
echo "pending: $(kubectl get pods -l app=density --field-selector=status.phase=Pending --no-headers | wc -l | tr -d ' ')"
kubectl get events --field-selector reason=FailedScheduling --sort-by=.lastTimestamp 2>/dev/null | tail -2
echo "-- node memory and sandbox slots in use"
kubectl describe node | grep -A8 'Allocated resources'

echo "== cleanup"
kubectl delete -f "$ROOT/k8s/tests/density.yaml" -f "$ROOT/k8s/tests/pods.yaml" --wait=false

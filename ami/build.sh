#!/usr/bin/env bash
# Builds the Nitro Sandbox node AMI with AWS's own Packer template.
# Starts one temporary EC2 builder, snapshots it into an AMI in $REGION, terminates the builder.
# Cost: about 30 minutes of one m5.xlarge, then snapshot storage until the AMI is deleted.
source "$(dirname "$0")/../scripts/lib.sh"
need aws git make packer

SRC="$CACHE_DIR/amazon-eks-ami"
if [ ! -d "$SRC/.git" ]; then
  git init -q "$SRC"
  git -C "$SRC" remote add origin "$UPSTREAM_REPO"
fi
git -C "$SRC" fetch -q --depth 1 origin "$UPSTREAM_COMMIT"
git -C "$SRC" checkout -q --detach FETCH_HEAD
[ "$(git -C "$SRC" rev-parse HEAD)" = "$UPSTREAM_COMMIT" ] || die "upstream checkout does not match the pinned commit"

confirm "Build the AMI in $REGION? This starts a billable EC2 builder instance."

make -C "$SRC" k8s="$K8S_VERSION" os_distro=al2023 arch="$ARCH" aws_region="$REGION" \
  enable_pod_isolation=true pod_isolation_firecracker_version="$FIRECRACKER_VERSION"

ami_id=$(aws ec2 describe-images --owners self \
  --filters 'Name=name,Values=*pod-isolation*' 'Name=state,Values=available' \
  --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
[ "$ami_id" != "None" ] || die "build finished but no pod-isolation AMI was found in $REGION"

aws ec2 create-tags --resources "$ami_id" \
  --tags "Key=project,Value=$PROJECT_TAG" "Key=upstream-commit,Value=$UPSTREAM_COMMIT"
echo "$ami_id" > "$STATE_DIR/ami-id"
echo "AMI $ami_id recorded in .state/ami-id"

#!/usr/bin/env bash
# Deletes the cluster and reports anything billable that is left.
# Pass --ami to also deregister the AMI and delete its snapshot.
source "$(dirname "$0")/lib.sh"
need aws eksctl

if aws eks describe-cluster --name "$CLUSTER_NAME" >/dev/null 2>&1; then
  confirm "Delete cluster $CLUSTER_NAME in $REGION?"
  eksctl delete cluster --name "$CLUSTER_NAME" --region "$REGION" --wait --disable-nodegroup-eviction
else
  echo "cluster $CLUSTER_NAME does not exist in $REGION"
fi

if [ "${1:-}" = "--ami" ] && [ -s "$STATE_DIR/ami-id" ]; then
  ami_id="$(cat "$STATE_DIR/ami-id")"
  confirm "Deregister AMI $ami_id and delete its snapshot?"
  snapshots=$(aws ec2 describe-images --image-ids "$ami_id" \
    --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text)
  aws ec2 deregister-image --image-id "$ami_id"
  for snapshot in $snapshots; do aws ec2 delete-snapshot --snapshot-id "$snapshot"; done
  rm -f "$STATE_DIR/ami-id"
fi

echo "== leftovers in $REGION (every list should be empty)"
echo "-- EKS clusters"
aws eks list-clusters --query clusters --output text
echo "-- CloudFormation stacks from eksctl"
aws cloudformation list-stacks \
  --query "StackSummaries[?starts_with(StackName,'eksctl-$CLUSTER_NAME') && StackStatus!='DELETE_COMPLETE'].[StackName,StackStatus]" \
  --output text
echo "-- running instances tagged for the project"
aws ec2 describe-instances \
  --filters "Name=tag:project,Values=$PROJECT_TAG" 'Name=instance-state-name,Values=pending,running,stopping,stopped' \
  --query 'Reservations[].Instances[].[InstanceId,InstanceType,State.Name]' --output text
echo "-- unattached volumes"
aws ec2 describe-volumes --filters 'Name=status,Values=available' \
  --query 'Volumes[].[VolumeId,Size,CreateTime]' --output text
echo "-- NAT gateways"
aws ec2 describe-nat-gateways --filter 'Name=state,Values=pending,available' \
  --query 'NatGateways[].NatGatewayId' --output text
echo "-- load balancers"
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName' --output text
echo "-- unassociated Elastic IPs"
aws ec2 describe-addresses --query 'Addresses[?AssociationId==null].PublicIp' --output text
echo "== still billed by design: the AMI snapshot (remove with: scripts/down.sh --ami)"
aws ec2 describe-images --owners self --filters 'Name=name,Values=*pod-isolation*' \
  --query 'Images[].[ImageId,Name]' --output text

if [ -s "$STATE_DIR/up-since" ]; then
  echo "cluster was created at $(cat "$STATE_DIR/up-since") UTC; now $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  rm -f "$STATE_DIR/up-since"
fi

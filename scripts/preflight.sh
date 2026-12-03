#!/usr/bin/env bash
# Read-only checks. Creates nothing and costs nothing.
source "$(dirname "$0")/lib.sh"
need aws jq curl

echo "== tools"
for tool in packer eksctl kubectl make git; do
  printf '%-8s %s\n' "$tool" "$(command -v "$tool" || echo MISSING)"
done

echo "== identity"
aws sts get-caller-identity --query Arn --output text | sed -E 's/[0-9]{12}/<account>/'

echo "== AWS Config recorders in $REGION (0 means cluster churn is not billed per item)"
aws configservice describe-configuration-recorder-status \
  --query 'length(ConfigurationRecordersStatus[?recording==`true`])' --output text

echo "== EKS $K8S_VERSION support status"
aws eks describe-cluster-versions \
  --query "clusterVersions[?clusterVersion=='$K8S_VERSION'].[clusterVersion,versionStatus,endOfStandardSupportDate]" \
  --output text

echo "== $INSTANCE_TYPE: enclave support, vCPUs, memory MiB, zones"
aws ec2 describe-instance-types --instance-types "$INSTANCE_TYPE" \
  --query 'InstanceTypes[].[NitroEnclavesSupport,VCpuInfo.DefaultVCpus,MemoryInfo.SizeInMiB]' --output text
aws ec2 describe-instance-type-offerings --location-type availability-zone \
  --filters "Name=instance-type,Values=$INSTANCE_TYPE" \
  --query 'InstanceTypeOfferings[].Location' --output text

echo "== on-demand price per hour (USD)"
aws pricing get-products --region us-east-1 --service-code AmazonEC2 --filters \
  "Type=TERM_MATCH,Field=instanceType,Value=$INSTANCE_TYPE" \
  "Type=TERM_MATCH,Field=regionCode,Value=$REGION" \
  Type=TERM_MATCH,Field=operatingSystem,Value=Linux \
  Type=TERM_MATCH,Field=tenancy,Value=Shared \
  Type=TERM_MATCH,Field=preInstalledSw,Value=NA \
  Type=TERM_MATCH,Field=capacitystatus,Value=Used \
  --query 'PriceList[0]' --output text | jq -r '.terms.OnDemand[].priceDimensions[].pricePerUnit.USD'

echo "== on-demand vCPU quota covers one node"
quota=$(aws service-quotas get-service-quota --service-code ec2 --quota-code L-1216C47A \
  --query 'Quota.Value' --output text)
vcpus=$(aws ec2 describe-instance-types --instance-types "$INSTANCE_TYPE" \
  --query 'InstanceTypes[0].VCpuInfo.DefaultVCpus' --output text)
awk -v q="$quota" -v v="$vcpus" 'BEGIN { print (q >= v * 2 ? "ok" : "TOO LOW: node plus AMI builder need " v * 2 " vCPUs") }'

echo "== base EKS AMI for $K8S_VERSION"
aws ssm get-parameter \
  --name "/aws/service/eks/optimized-ami/$K8S_VERSION/amazon-linux-2023/$ARCH/standard/recommended/image_name" \
  --query Parameter.Value --output text

echo "== upstream commit exists"
git ls-remote "$UPSTREAM_REPO" | grep -q "$UPSTREAM_COMMIT" && echo "ok (a branch or tag head)" \
  || echo "not a current head; build.sh fetches it by SHA"

echo "== clusters already running in $REGION"
aws eks list-clusters --query clusters --output text

echo "== custom AMIs already built"
aws ec2 describe-images --owners self --filters 'Name=name,Values=*pod-isolation*' \
  --query 'Images[].[ImageId,Name,CreationDate]' --output text

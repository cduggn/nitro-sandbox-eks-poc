# Pre-flight results

Run on 2026-12-03 with `scripts/preflight.sh` and a few one-off read-only commands. Nothing was created.

| Check | Result |
|---|---|
| AWS Config recorder in `eu-west-2` | None. `eu-west-1` is the only region in the account with one. |
| EKS 1.36 in `eu-west-2` | Standard support until 2027-08-02. 1.37 is the default version. |
| `m6a.xlarge` | Nitro Enclaves supported, 4 vCPUs, 16 GiB, offered in all three zones. |
| On-demand price | `m6a.xlarge` $0.1998, `c6a.xlarge` $0.1818, `m6g.large` $0.0888, `c6g.large` $0.0808 an hour. |
| Spot price | `m6a.xlarge` about $0.08, `m6g.large` about $0.045 an hour. Spot support for sandbox nodes is unverified. |
| On-demand vCPU quota | Enough for the node and the AMI builder together. |
| Base EKS AMI for 1.36 | `amazon-eks-node-al2023-x86_64-standard-1.36-v20261119`. |
| Sandbox guest image | The published 1.36 `amd64` image downloads over HTTPS without credentials. |
| Pinned upstream commit | Fetches by SHA and contains `install-pod-isolation.sh`. |
| Existing clusters or sandbox AMIs | None. |
| Local tools | `packer` and `eksctl` missing. `kubectl`, `make`, `git`, `jq` present. |

## Findings that changed the plan

- `eksctl` has an `enclaveEnabled` field, but only on self-managed node groups. The cluster definition uses one for that reason.
- The AWS CLI is signed in as the account root user. `eksctl` will work, but the cluster's admin access entry will belong to root. An IAM role or user for the POC is closer to how an enterprise account runs.
- The AMI reserves `95%-1G` of node memory for sandboxes. On a 16 GiB node that leaves about 1.8 GiB for the kubelet and every ordinary pod, including CoreDNS and the VPC CNI.

# nitro-sandbox-eks-poc

A lean proof of concept for AWS Nitro Sandboxes on Amazon EKS, using a custom node AMI instead of EKS Auto Mode.
A Nitro Sandbox runs one pod in its own Firecracker microVM, isolated by the Nitro hypervisor.

**Next phase:** the project moves from Nitro Sandboxes to Kata Containers and workload identity. See the draft [feature specification](specs/001-kata-workload-identity/spec.md).

**Status on 2026-12-09:** first run complete, see [First run](#first-run). The cluster is deleted. The AMI is kept in `eu-west-2`. No budget alert exists.

## Moving parts

| Part | File | Runs when | Costs |
|---|---|---|---|
| Settings | `config.env` | Sourced by every script | Nothing |
| Pre-flight checks | `scripts/preflight.sh` | Any time, read-only | Nothing |
| Budget alert | `scripts/budget.sh` | Once, before the first build | Nothing |
| AMI build | `ami/build.sh` | Once per AMI, about 30 minutes | Builder instance, then snapshot storage |
| Cluster definition | `cluster/cluster.yaml.tmpl` | Rendered by `up.sh` | Nothing |
| Cluster up | `scripts/up.sh` | Start of a session | About $0.31 an hour until `down.sh` |
| RuntimeClasses | `k8s/runtimeclasses.yaml` | Applied by `up.sh` | Nothing |
| Test workloads | `k8s/tests/`, `scripts/test.sh` | During a session | Nothing extra |
| Cluster down | `scripts/down.sh` | End of every session | Stops the hourly cost |

## Run order

```bash
scripts/preflight.sh                              # read-only
BUDGET_EMAIL=you@example.com scripts/budget.sh    # once
ami/build.sh                                      # once, asks before starting the builder
scripts/up.sh --dry-run                           # renders and validates the cluster definition
scripts/up.sh                                     # asks before creating anything
scripts/test.sh                                   # the POC checks
scripts/down.sh                                   # every session; add --ami to remove the AMI too
```

Every script that creates or deletes something asks for `yes` first.

## Tools

`aws`, `kubectl`, `git`, `make` and `jq` are assumed. Two more are needed before the first build:

```bash
brew install hashicorp/tap/packer
brew install eksctl
```

## What the AMI is

`ami/build.sh` checks out a pinned commit of [awslabs/amazon-eks-ami](https://github.com/awslabs/amazon-eks-ami) and runs its Packer build with `enable_pod_isolation=true`. No AMI script is maintained here.

AWS does not publish a ready-made sandbox AMI. Its build documentation says `enable_pod_isolation` stays `false` for published AMIs, and no roadmap item promises one as of 2026-12-14. The only route without a build is EKS Auto Mode.

The build takes the standard EKS Amazon Linux 2023 node image and adds:

- the sandbox runtime shim `containerd-shim-nitro-sandbox-v2`, which also runs as a CRI proxy between kubelet and containerd
- the guest image that boots inside every sandbox
- Firecracker and its jailer, version 1.18.0 or later
- the kernel argument `nitro_enclaves.mempool=95%-1G`, which reserves most of the node's memory for sandboxes
- the `isolated-sandbox` and `confidential-sandbox` containerd handlers and the node label `eks.amazonaws.com/nitro-sandbox=true`

The result is an AMI with a `-pod-isolation` name suffix, stored in your own account in one region, backed by an EBS snapshot. Its ID is written to `.state/ami-id`, which is not committed.

## Cost

Prices are for `eu-west-2`, read from the AWS pricing API on 2026-12-03 unless marked as an estimate.

| Item | Cost |
|---|---|
| EKS control plane | $0.10 an hour |
| One `m6a.xlarge` node | $0.1998 an hour |
| Node disk and public IP | About $0.01 an hour (estimate) |
| **A session** | **About $0.31 an hour** |
| AMI build | About $0.15 once (estimate) |
| AMI snapshot | Under $1 a month until deleted (estimate) |

Three sessions of three hours come to about $3. The same cluster left running costs about $225 a month, so `scripts/down.sh` at the end of every session is the control that matters.

## Decisions

- **Region `eu-west-2`.** The account records every resource change with AWS Config in `eu-west-1` at $0.003 an item. `eu-west-2` has no recorder.
- **Self-managed node group.** `eksctl` exposes `enclaveEnabled` only on self-managed node groups. A managed node group needs a separate launch template with `EnclaveOptions.Enabled=true`, which is the next step toward an enterprise setup once the basics work.
- **Public subnets, no NAT gateway.** A NAT gateway costs about $35 a month.
- **`m6a.xlarge`.** Nitro Sandboxes exclude the `.large` size of every x86 family. This is the cheapest x86 size with 16 GiB. Graviton `m6g.large` is supported at $0.0888 an hour if arm64 is acceptable.

## First run

Run on 2026-12-07 to 2026-12-09 with Kubernetes 1.36.5 on one `m6a.xlarge`.

| Check | Result |
|---|---|
| AMI build | 15 minutes 37 seconds. Firecracker, the sandbox shim and the guest image installed. |
| Node | Joined with `eks.amazonaws.com/nitro-sandbox=true` and 20 sandbox slots. `eksctl` bootstrapped the custom AMI on the self-managed group with no extra configuration. |
| System pods | CoreDNS, VPC CNI, kube-proxy and metrics-server all ran in the memory left outside the sandbox pool. |
| Own kernel | Node and plain pod `6.18.65-130.183.amzn2023`; sandboxed pod `6.18.62`. |
| Start time | Plain pod 3 s, sandboxed pods 6 s, created to Ready, one-second resolution, first image pull included. |
| Density | 20 sandboxes ran on the node. The 21st and 22nd stayed Pending with `Insufficient eks.amazonaws.com/nitro-sandbox`. |
| Network-isolated pod | DNS lookup failed and one address was present. |
| Memory at 20 sandboxes | Pod memory requests totalled 7196 Mi, 49% of what the node reports as allocatable. |
| Cluster admin | The account root user created the cluster and `kubectl` worked with no extra access entry. |
| Instance metadata | Inconclusive. The test calls the metadata service without a token, and the node rejects that for every pod with 401. |

Lessons:

- **Tear down in the same sitting.** The cluster stayed up about 48 hours because the AWS session expired before `scripts/down.sh` ran. That cost about $13 before tax against a planned $3.
- **Packer cannot read an `aws login` session.** The build needed a temporary AWS config whose `credential_process` calls `aws configure export-credentials --format process`. `eksctl` reads the session directly.
- **The metadata test needs a token request** to show a difference between plain and sandboxed pods.

## Not yet verified

- How a pod's CPU and memory limits map to sandbox size, and what the memory reservation leaves for ordinary pods on a 16 GiB node.
- Whether Spot instances work for sandbox nodes.

See [docs/decision.md](docs/decision.md) for a go or no-go matrix against Kata Containers and plain containers, [docs/architecture.md](docs/architecture.md) for the topology and how the two microVM designs differ, [docs/preflight.md](docs/preflight.md) for the pre-flight results and [docs/sources.md](docs/sources.md) for where each fact comes from.

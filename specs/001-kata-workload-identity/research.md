# Research record for feature 001

Read on 2026-12-15. "Sourced" means the page was read and says this. "Inferred" means reasoning from sourced facts. Nothing here has been tested in this repository.

## SPIFFE delivery into a Kata guest

| Finding | Label | Source |
|---|---|---|
| virtio-fs does not carry Unix domain sockets between host and guest. Opening one gives local IPC inside the guest | Sourced | [kata-dev mailing list, virtio-fs author](https://lists.katacontainers.io/pipermail/kata-dev/2019-January/000631.html) |
| A Kata pod that dials the SPIRE agent socket gets `connection refused`. A SPIRE maintainer states that SPIRE must ask the node's kernel about the caller | Sourced | [spiffe/spire issue 4522](https://github.com/spiffe/spire/issues/4522), [kata-containers issue 8024](https://github.com/kata-containers/kata-containers/issues/8024) |
| The follow-up request for Kata support closed stale with no implementation | Sourced | [spiffe/spire issue 4531](https://github.com/spiffe/spire/issues/4531) |
| SPIRE's Kubernetes attestor finds the pod from the caller's process ID and cgroup, then asks the kubelet | Sourced | [SPIRE concepts](https://spiffe.io/docs/latest/spire-about/spire-concepts/), [k8s workload attestor](https://github.com/spiffe/spire/blob/main/doc/plugin_agent_workloadattestor_k8s.md) |
| The SPIRE agent's Workload API listens on a Unix socket only, with no TCP or vsock listener | Sourced | [SPIRE agent reference](https://github.com/spiffe/spire/blob/main/doc/spire_agent.md) |
| cert-manager's SPIFFE CSI driver generates a key on the node, requests a certificate with the pod's service account token, and writes files to a memory-backed volume | Sourced | [csi-driver-spiffe](https://cert-manager.io/docs/usage/csi-driver-spiffe/) |
| Those files reach a Kata guest over virtio-fs | Inferred | No primary source tests it |
| A vsock proxy forwards the Workload API into Kata guests on QEMU. It attests at pod level, needs a privileged host component, and the vsock is reachable by all Kata guests | Sourced | [NVIDIA kata-uds-proxy](https://docs.nvidia.com/workload-identity/components/kata-uds-proxy.md) |
| Evidence from inside a guest needs a trusted execution environment and a key broker | Sourced | [Confidential Containers attestation](https://confidentialcontainers.org/docs/attestation/) |
| In every delivery method found, components outside the guest bind the identity to pod, service account, or namespace | Inferred | From the rows above |

## Defakto

| Finding | Label | Source |
|---|---|---|
| Defakto, formerly SPIRL, is a non-human identity platform built on SPIFFE. A cloud control plane manages self-hosted trust domain servers and node agents | Sourced | [defakto.security](https://www.defakto.security/), [concepts](https://d.defakto.security/mint/concepts) |
| The Kubernetes install adds a node agent, a controller, and the upstream SPIFFE CSI driver | Sourced | [agent install](https://d.defakto.security/mint/install/spirl-agent/kubernetes) |
| Signing keys are generated in-cluster by default. A cloud key manager is optional | Sourced | [key manager](https://d.defakto.security/mint/configuration/svid-issuance/key-manager/) |
| No pricing, free tier, or trial is published. Both calls to action lead to a demo request | Sourced | [demo page](https://www.defakto.security/demo/) |
| Kata, gVisor, and Firecracker are not mentioned in the documentation read | Sourced | Same pages |
| Defakto inherits the Kata socket limit because it ships the same CSI driver | Inferred | From the rows above |

## Agent Substrate

Read from the repository at `main` and release v1.1.0, dated 2026-12-15.

| Finding | Label | Source |
|---|---|---|
| An actor is the unit of work. A worker pod hosts several actors, each in its own sandbox. An actor can resume on a different worker | Sourced | [glossary](https://github.com/agent-substrate/substrate/blob/main/docs/reference/glossary.md), [architecture](https://github.com/agent-substrate/substrate/blob/main/docs/concepts/architecture.md) |
| Sandbox classes are `gvisor` and `microvm`. The microVM class is Kata on Cloud Hypervisor, with virtio-fs and memory snapshots | Sourced | [sandbox classes](https://github.com/agent-substrate/substrate/blob/main/docs/reference/sandbox-classes.md) |
| The microVM runtime fetches its guest toolchain at run time and does not use a cluster Kata install | Sourced | [microvm-local](https://github.com/agent-substrate/substrate/blob/main/docs/dev/microvm-local.md) |
| Actor identity is `spiffe://substrate-actor.local/actor/<atespace>/<name>`, an X.509 certificate valid for one hour, issued by a built-in certificate authority | Sourced | [API guide](https://github.com/agent-substrate/substrate/blob/main/docs/reference/api-guide.md) |
| Worker identity is `spiffe://cluster.local/ns/<namespace>/sa/<name>` | Sourced | [authentication](https://github.com/agent-substrate/substrate/blob/main/docs/guides/authentication.md) |
| A helper named `atunnel` holds the actor's private key outside the sandbox. The egress gateway checks the certificate and the actor's state, then injects credentials | Sourced | [egress traffic](https://github.com/agent-substrate/substrate/blob/main/docs/guides/egress-traffic.md), [credential injection](https://github.com/agent-substrate/substrate/blob/main/docs/guides/egress-credential-injection.md) |
| Credentials name the logical actor and stay the same when it moves between workers | Sourced | [threat model](https://github.com/agent-substrate/substrate/blob/main/docs/security/threat-model.md) |
| A new key on each resume | Inferred | From "before the actor's workload starts" in the same page |
| Actors are invisible to SPIRE workload attestation | Sourced | [issue 973](https://github.com/agent-substrate/substrate/issues/973) |
| Kubernetes 1.36 or later with `PodCertificateRequest` and `ClusterTrustBundle` enabled | Sourced | [operator install](https://github.com/agent-substrate/substrate/blob/main/docs/guides/operator-install.md) |
| Install is a Go command-line tool with PostgreSQL and an object store. The smallest install is one node on kind | Sourced | [quickstart](https://github.com/agent-substrate/substrate/blob/main/docs/get-started/quickstart.md) |
| No EKS guide. Open issues cover GKE-specific credential paths and autoscaling on the KVM device | Sourced | Issues [2669](https://github.com/agent-substrate/substrate/issues/2669), [2691](https://github.com/agent-substrate/substrate/issues/2691), [1782](https://github.com/agent-substrate/substrate/issues/1782) |
| Snapshots upload as plaintext. On S3 one node credential reads the whole bucket. Worker scrub between actors is in progress. Workers run as root with `SYS_ADMIN` and unconfined seccomp | Sourced | [security](https://github.com/agent-substrate/substrate/blob/main/docs/security/security.md), issues [3998](https://github.com/agent-substrate/substrate/issues/3998), [4126](https://github.com/agent-substrate/substrate/issues/4126) |
| Release v1.1.0 ships only `ateworker-gvisor` and `ateworker-microvm`. No QEMU option exists in the tree | Sourced | Repository tree at `main`, 2026-12-15 |
| A Kata shim worker that named QEMU, Cloud Hypervisor, Firecracker, and Dragonball was proposed and closed unmerged on 2026-10-27. It could not checkpoint, so a suspend crashed the actor | Sourced | [pull request 3224](https://github.com/agent-substrate/substrate/pull/3224), [issue 1738](https://github.com/agent-substrate/substrate/issues/1738) |
| Kubernetes 1.37 serves both certificate APIs at `v1` by default. On 1.36 they need feature gates on the control plane and every kubelet. 1.35 and earlier do not work | Sourced | [operator install](https://github.com/agent-substrate/substrate/blob/main/docs/guides/operator-install.md) |
| The source handles ECR credentials, EKS Pod Identity, and S3 | Sourced | `cmd/atelet/internal/credentialprovider/credentialprovider.go`, `cmd/atelet/main.go` |
| EKS has offered Kubernetes 1.37 since October 2026 | Sourced | [AWS announcement](https://www.amazonaws.cn/en/new/2026/amazon-eks-and-amazon-eks-distro-kubernetes-version-1-37/), [EKS versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) |
| EKS 1.37 serves `PodCertificateRequest` and `ClusterTrustBundle` | Inferred | From the two rows above. Not checked on a cluster |
| Whether suspend on idle is automatic. The architecture page and the quickstart disagree | Unverified | Same pages |

## Certificate issuance cost

| Finding | Label | Source |
|---|---|---|
| A SPIRE server with no upstream authority signs from a self-generated root | Sourced | [SPIRE concepts](https://spiffe.io/docs/latest/spire-about/spire-concepts/) |
| cert-manager's SPIFFE CSI driver works with an in-cluster CA issuer bootstrapped from a self-signed issuer | Sourced | [installation](https://cert-manager.io/docs/usage/csi-driver-spiffe/installation/) |
| AWS Private CA costs $400 a month in general-purpose mode and $50 in short-lived mode, plus per-certificate fees | Sourced | [pricing](https://aws.amazon.com/private-ca/pricing/) |

## Kata on EKS

The install procedure, instance types, and prices are in the `kata-on-eks` repository. That procedure has not been run on a live cluster.

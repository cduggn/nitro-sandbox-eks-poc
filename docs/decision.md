# Go or no-go: Nitro Sandboxes, Kata or plain containers

A decision aid for running untrusted workloads, such as agent-generated code, on Amazon EKS.

Each cell is marked **measured** (first run in this repo), **docs** (AWS documentation or the AMI source, see [sources.md](sources.md)), **secondary** (launch coverage, not AWS documentation) or **memory** (general knowledge, not checked for this repo). Kata has not been run here, so its column has no measured cells.

## Decision matrix

| Criterion | Plain containers (runc) | Kata Containers on EKS | Nitro Sandboxes on EKS |
|---|---|---|---|
| **Kernel the workload sees** | The node's kernel, shared with every pod | Its own guest kernel (**memory**) | Its own guest kernel (**measured**) |
| **What must break for a pod to reach the node** | One kernel or runtime bug | The VMM or the node kernel's KVM (**memory**) | The Nitro Hypervisor, the same boundary that separates EC2 customers (**docs**) |
| **Blast radius of a pod escape** | The node, every pod on it, and the node's IAM role | The node, every pod on it, and the node's IAM role (**memory**) | None on the node if the hypervisor holds. The sandbox still reaches whatever its network and pod identity allow |
| **Blast radius of a compromised node** | Every pod on it | Every pod on it (**memory**) | Isolated mode: every sandbox on it, since the node can exec and read their disks. Confidential mode: sandbox memory stays unreadable (**docs**) |
| **Instance metadata exposure** | Blocked only if you configure it | Blocked only if you configure it (**memory**) | Returns region and zone only (**secondary**; our test was inconclusive) |
| **Feature charge** | None | None | None (**docs**) |
| **Instances it runs on** | Any | `.metal`, or types with nested virtualization such as C8i, M8i, R8i (**docs**) | Enclave-capable types above the smallest size, no flex types, nested virtualization off (**docs**) |
| **Cost per sandbox** | Not applicable | Not measured | About 1 cent an hour: 20 sandboxes on a $0.1998 node (**measured**) |
| **Memory overhead per pod** | None | Not measured | 256 Mi isolated, 512 Mi confidential (**docs**) |
| **Node memory model** | Shared on demand | Shared on demand (**memory**) | Pool reserved at boot, `95%-1G`, so the node is in effect dedicated to sandboxes (**docs**) |
| **Density cap** | Pod limit of the node | Memory and CPU only (**memory**) | 5 per vCPU, 896 per node (**docs**); 20 on 4 vCPU (**measured**) |
| **Start time** | 3 s (**measured**) | Not measured | 6 s, first image pull included (**measured**) |
| **Kubernetes version** | Any | Any supported (**memory**) | 1.36 or 1.37 only (**docs**) |
| **What you build and maintain** | Nothing | Kata install, guest kernel and image, upgrades (**memory**) | A custom node AMI per Kubernetes version. AWS publishes none (**docs**) |
| **Who supports it** | AWS | Community project, your own team (**memory**) | AWS (**docs**) |
| **Maturity** | Standard | In production use for years (**memory**) | Launched November 2026 (**secondary**) |
| **GPU in the sandbox** | Yes | Possible with some VMMs (**memory**) | Not supported (**docs**) |
| **Known gaps** | None | Varies by VMM (**memory**) | No `hostNetwork`, EBS volumes single-pod only, no snapshot or pause (**secondary**); open requests for Istio ambient and CSI volumes |
| **Node hidden from the operator** | No | Needs the separate Confidential Containers project (**memory**) | Built in as confidential mode, with attestation (**docs**) |
| **Runs outside AWS** | Yes | Yes | No |
| **Evidence in this repo** | Baseline in the first run | None | First run complete |

## Go for Nitro Sandboxes when all of these hold

- The workload runs on AWS only.
- The cluster can run Kubernetes 1.36 or later.
- The sandboxed workload needs no GPU and no `hostNetwork`.
- The team accepts owning an AMI build per Kubernetes version, or accepts EKS Auto Mode.
- A one-month-old feature is acceptable for the workload's risk level.

## No-go for Nitro Sandboxes, look at Kata, when any of these hold

- The same platform must run on another cloud or on premises.
- The sandbox needs a GPU.
- The cluster cannot reach Kubernetes 1.36.
- The workload depends on a feature in the known gaps row.

## Stay on plain containers when

- The code is first-party and trusted, and namespaces, network policy and pod security already meet the requirement.

## What this decision still lacks

- Any measurement of Kata: cost per sandbox, overhead and start time on a nested-virtualization instance.
- A confidential-mode run.
- A working metadata test, and a test of an escape attempt or a noisy neighbour.
- Start time with the image already cached, and with a warm pool.
- Behaviour at a node failure, and the AMI rebuild cycle across a Kubernetes upgrade.

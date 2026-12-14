# Architecture

Each statement is marked **measured** (seen in the first run), **docs** (AWS documentation or the AMI source, listed in [sources.md](sources.md)) or **memory** (general knowledge of Kata Containers, not checked for this repo).

## Topology of the first run

```
  laptop: eksctl, kubectl
     |
     |  HTTPS to the public cluster endpoint
     v
+--------------------------- eu-west-2 ----------------------------+
|                                                                  |
|   EKS control plane, Kubernetes 1.36 (managed by AWS)            |
|     |                                                            |
|   VPC with public subnets, no NAT gateway                        |
|     |                                                            |
|   +-- node: m6a.xlarge, 4 vCPU, 16 GiB, enclaves enabled ------+ |
|   |   AMI: amazon-eks-al2023-pod-isolation-node-1.36           | |
|   |                                                            | |
|   |   kubelet -> CRI proxy -> containerd                       | |
|   |                               |                            | |
|   |              +----------------+----------------+           | |
|   |              |                                 |           | |
|   |            runc              containerd-shim-nitro-sandbox | |
|   |              |                                 |           | |
|   |         plain pods                  Firecracker, one per   | |
|   |      (CoreDNS, VPC CNI,              sandboxed pod         | |
|   |       metrics-server)                          |           | |
|   +------------------------------------------------|-----------+ |
|                                                    v             |
|                                    20 sandboxes, each its own VM |
+------------------------------------------------------------------+
```

- One self-managed node group of one node, built from the custom AMI. **measured**
- A pod opts in with `runtimeClassName: isolated-sandbox`. Every other pod runs under runc on the node as usual. **measured**
- The node advertised 20 sandbox slots, which is 5 for each of its 4 vCPUs. **measured**
- The CRI proxy comes from the AMI source. The EKS guide does not describe it. **docs**

## Where the microVM runs

This is the difference that matters. A Nitro Sandbox is a sibling of the node. A Kata microVM is a child of the node.

### Nitro Sandbox

```
+---------------------- Nitro Hypervisor (AWS) ---------------------+
|                                                                   |
|  +------ node (parent instance) ------+     +---- sandbox ------+ |
|  |                                    |     |                   | |
|  |  kubelet, containerd               |     |  own Linux kernel | |
|  |  shim                              |     |  sandbox agent    | |
|  |  Firecracker: creates the sandbox  | vsock  containerd       | |
|  |    and serves its virtual devices  |<--->|  pod containers   | |
|  |  Nitro Enclaves driver             | virtio                  | |
|  |  memory pool reserved at boot      |     |                   | |
|  |                                    |     |                   | |
|  +------------------------------------+     +-------------------+ |
|                                                                   |
+-------------------------------------------------------------------+
   The hypervisor separates node and sandbox. No KVM on the node.
```

- The sandbox runs on the Nitro Hypervisor alongside its parent instance, the same way an EC2 instance does. Nested virtualization must be off. **docs**
- Firecracker on the node creates the sandbox through the Nitro Enclaves driver and implements its virtual devices: `virtio-net`, `virtio-blk` and `virtio-vsock`. **docs**
- Sandbox memory comes out of a pool the node reserves at boot. The AMI sets it to `95%-1G`. **docs**
- The sandboxed pod reported kernel `6.18.62` while the node reported `6.18.65-130.183.amzn2023`. **measured**

### Kata Containers

```
+------------ Nitro Hypervisor, or bare hardware on .metal ---------+
|                                                                   |
|  +------ node ------------------------------------------------+   |
|  |                                                            |   |
|  |  kubelet, containerd                                       |   |
|  |  containerd-shim-kata-v2                                   |   |
|  |  VMM: QEMU, Cloud Hypervisor or Firecracker                |   |
|  |  node kernel with KVM (/dev/kvm)                           |   |
|  |                                                            |   |
|  |     +---- Kata microVM, nested inside the node ----+       |   |
|  |     |  guest kernel, kata-agent, pod containers    |       |   |
|  |     +----------------------------------------------+       |   |
|  |                                                            |   |
|  +------------------------------------------------------------+   |
|                                                                   |
+-------------------------------------------------------------------+
   The node's own kernel separates pod from node, through KVM.
```

- The microVM is a process tree on the node, isolated by the node kernel's KVM. **memory**
- The node needs `/dev/kvm`, so on EC2 it must be a `.metal` instance or a type with nested virtualization, such as C8i, M8i or R8i. **docs** for the instance list, **memory** for the rest.

## Side by side

| | Nitro Sandbox | Kata Containers |
|---|---|---|
| Where the microVM runs | Beside the node, on the Nitro Hypervisor (**docs**) | Inside the node, on the node kernel's KVM (**memory**) |
| What enforces the boundary | The Nitro Hypervisor | The node's kernel and the VMM |
| Instance needed | Enclave-capable type, not the smallest size, nested virtualization off (**docs**) | `.metal`, or a type with nested virtualization |
| Is the node trusted | Isolated mode: yes. Confidential mode: no, with attestation (**docs**) | Yes (**memory**) |
| Memory | Pool reserved at boot, 256 Mi fixed overhead per isolated pod (**docs**) | Taken from node memory as pods start (**memory**) |
| GPU passthrough | Not supported (**docs**) | Possible with some VMMs (**memory**) |
| Runs outside AWS | No | Yes, anywhere with KVM |
| In this repo | Measured in the first run | Not run |

## Two modes

- **Isolated:** the pod's code is untrusted and the node is trusted. `kubectl exec`, logs and stats work. This is the mode the first run used. **docs**, exec and logs **measured**.
- **Confidential:** the node is untrusted as well. The node cannot read the sandbox's memory, exec and stdin are denied, and secrets are released by KMS only when the sandbox's attested measurements match the key policy. **docs**, not run here.

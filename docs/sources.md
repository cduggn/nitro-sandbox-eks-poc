# Sources

Each fact used in this repo, with where it comes from. "Read" means the page was fetched and read on 2026-12-03.

| Fact | Source | Status |
|---|---|---|
| Build flag, Kubernetes 1.36 and 1.37 only, kernel 6.18.51 or later, Firecracker 1.18.0 or later, `-pod-isolation` suffix | [amazon-eks-ami: AL2023 usage](https://github.com/awslabs/amazon-eks-ami/blob/main/doc/usage/al2023.md) | Read |
| Memory pool `95%-1G`, node label, containerd handlers, CRI proxy | [install-pod-isolation.sh](https://github.com/awslabs/amazon-eks-ami/blob/main/templates/al2023/provisioners/install-pod-isolation.sh) and its `runtime/pod-isolation` files | Read |
| RuntimeClass manifests, 256 Mi and 512 Mi overhead, AMI components | [Create and update a Nitro Sandbox AMI](https://docs.aws.amazon.com/eks/latest/userguide/sandboxing-ami-create-update.html) | Read |
| `sandbox.amazonaws.com/network-isolated` annotation, isolated and confidential modes | [Sandboxing on Amazon EKS](https://docs.aws.amazon.com/eks/latest/userguide/sandboxing.html) | Read |
| Density caps of 5 times the node's vCPUs, no GPU passthrough, `hostPath` resolves inside the sandbox, privileged applies inside the sandbox only | [Considerations](https://docs.aws.amazon.com/eks/latest/userguide/sandboxing-limitations.html) | Read in part |
| Supported instance types, no extra charge, flex instances excluded | [Isolate workloads with AWS Nitro Sandboxes](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/amazon-ec2-nitro-sandboxes.html) | Read in part |
| `enclaveEnabled` on self-managed node groups, no bootstrap override for Amazon Linux 2023 custom AMIs | [eksctl source and custom AMI docs](https://github.com/eksctl-io/eksctl) | Read |
| Cold start of 3.2 to 3.7 seconds against 0.8 to 0.9 for an ordinary pod | Third-party newsletter | Measured on 2026-12-09: sandboxed 6 s against 3 s for an ordinary pod, one-second resolution, first image pull included |

Not read yet: [Run a pod in isolated mode](https://docs.aws.amazon.com/eks/latest/userguide/sandboxing-isolated-setup.html), [Resource isolation and throttling](https://docs.aws.amazon.com/eks/latest/userguide/sandboxing-resource-isolation.html), and [Download and verify the runtime binaries](https://docs.aws.amazon.com/eks/latest/userguide/sandboxing-download-binaries.html).

# Feature specification: Kata workload identity on EKS

| | |
|---|---|
| Feature branch | `spec/001-kata-workload-identity` |
| Created | 2026-12-15 |
| Status | Draft, awaiting review |
| Supersedes | The Nitro Sandboxes first run recorded in the [README](../../README.md) |
| Evidence | [research.md](research.md) lists the source for every external fact used here |

## Summary

This feature replaces the Nitro Sandboxes example with two Kata Containers examples on Amazon EKS, then uses them to answer one question. When a workload runs in a microVM, what does its identity name, and who vouches for it?

The first example is a standard Kata pod, where one pod maps to one microVM. The second is Agent Substrate, where one worker pod hosts many microVM tasks that start, suspend, and resume. Both run on EKS, on a node group of EC2 instances with nested virtualization. Open-source SPIRE issues the identities for standard pods. Agent Substrate issues its own.

The deliverable of this phase is the specification. A runnable demo follows in the plan and task phases.

## Terms

| Term | Meaning in this spec |
|---|---|
| Node | An EC2 instance in the EKS node group, with nested virtualization enabled |
| Guest | The microVM that Kata starts, with its own kernel |
| Worker | An Agent Substrate worker pod. It hosts several actors |
| Actor | Agent Substrate's unit of work, one microVM task inside a worker. This is the "task" in the original brief |
| SVID | A SPIFFE Verifiable Identity Document, here an X.509 certificate that carries a SPIFFE ID |
| Issuer | The component that signs SVIDs |

## User scenarios and testing

Each story delivers value alone and has its own test. Build them in priority order.

### User story 1: Run a Kata pod on EKS (priority P1)

A platform engineer creates an EKS cluster whose node group uses nested virtualization, installs Kata with the QEMU hypervisor and virtio-fs, and proves that a pod runs in its own guest.

**Why this priority.** Every later story depends on a working Kata node. Kata has not been run in this account.

**Independent test.** Start one ordinary pod and one Kata pod from the same image and compare what each reports.

**Acceptance scenarios**

1. **Given** a new cluster, **when** the node joins, **then** the node exposes `/dev/kvm` and reports the Kata runtime classes.
2. **Given** a pod with the Kata QEMU runtime class, **when** it starts, **then** it reports a kernel version different from the node's kernel.
3. **Given** the same pod, **when** it lists its mounts, **then** the container root filesystem is a virtio-fs mount.
4. **Given** the session is finished, **when** the operator runs the teardown, **then** no billable resource from the session remains.

### User story 2: Give a Kata pod a SPIFFE identity (priority P2)

A security engineer issues an SVID to a Kata pod, uses it to authenticate to a verifier, and records what the identity is bound to.

**Why this priority.** This is the common case for Kata in production. It also exposes the main design constraint, which is that the standard SPIFFE delivery path does not cross the guest boundary.

**Independent test.** A verifier service accepts connections only from one expected SPIFFE ID. The Kata pod connects with its SVID.

**Acceptance scenarios**

1. **Given** the issuer and a runc pod, **when** the pod requests an SVID through the standard Workload API socket, **then** it receives one. This is the control.
2. **Given** the same configuration and a Kata pod, **when** the pod dials the Workload API socket, **then** the result is recorded. Research predicts `connection refused`.
3. **Given** a delivery method that works across the guest boundary, **when** the Kata pod starts, **then** it holds an SVID whose SPIFFE ID names its namespace and service account.
4. **Given** that SVID, **when** the pod connects to the verifier over mutual TLS, **then** the verifier accepts it and rejects a pod with a different identity.
5. **Given** one pod specification, **when** it runs once under runc and once under Kata, **then** both runs receive the same SPIFFE ID. This shows that the guest contributes nothing to the identity.

### User story 3: Separate worker identity from actor identity in Agent Substrate (priority P3)

A security engineer runs Agent Substrate with its microVM backend, then follows one actor through create, suspend, and resume, and records which identity belongs to the worker and which to the actor.

**Why this priority.** It depends on stories 1 and 2 for context, and it carries the highest feasibility risk. The project publishes no EKS guide.

**Independent test.** Run the project's counter demo with the microVM sandbox class. Inspect the worker's identity and the actor's identity before and after a resume.

**Acceptance scenarios**

1. **Given** a running worker, **when** its certificate is inspected, **then** its SPIFFE ID names the worker's namespace and service account.
2. **Given** two actors on one worker, **when** their identities are inspected, **then** each actor has its own SPIFFE ID and neither matches the worker's.
3. **Given** a suspended actor, **when** it resumes, **then** its SPIFFE ID is unchanged and its in-memory state is intact.
4. **Given** a resume that lands on a different worker, **when** identities are inspected, **then** the actor's SPIFFE ID is unchanged and the worker's differs.
5. **Given** a running actor, **when** code inside the sandbox searches for the actor's private key, **then** it finds none.
6. **Given** a suspended actor, **when** a request presents that actor's identity at the egress gateway, **then** the gateway rejects it.

### User story 4: Publish a security gap register (priority P2)

A reviewer reads one table that lists each identity and isolation gap, the evidence for it, and the control that would close it.

**Why this priority.** The register is the output that informs an enterprise decision. It can start from research and gain measured evidence as stories 1 to 3 run.

**Independent test.** Every row cites a source or a test result from this repository and carries an evidence label.

**Acceptance scenarios**

1. **Given** the register, **when** a reviewer picks any row, **then** the row states the gap, the evidence label, and a candidate control.
2. **Given** a completed story, **when** its results are recorded, **then** each affected row moves from sourced or inferred to measured, or is corrected.

### Edge cases

- The node group has no capacity for the chosen instance type in the chosen region.
- Kata's containerd configuration does not load on the current EKS Amazon Linux 2023 image. The install notes in the `kata-on-eks` repository flag this as unverified.
- A node joins after Kata is installed and does not receive the runtime.
- An SVID expires while the pod is running. The pod must receive a renewed SVID without a restart.
- The cluster runs Kubernetes 1.36, where the certificate APIs that Agent Substrate needs are off by default.
- Agent Substrate's node agent cannot find the image credential provider at the paths it expects. An open upstream issue reports those paths as specific to GKE.
- An actor's snapshot upload has not finished when its node fails.
- The AWS session expires before teardown. This happened in the first run and cost about $13.

## Requirements

### Functional requirements

Platform

- **FR-001** The cluster MUST use a node group whose instance type supports EC2 nested virtualization, with the option enabled in the launch template.
- **FR-002** The node group MUST be dedicated to Kata workloads through a label and a taint.
- **FR-003** Kata MUST be installed with the QEMU hypervisor and virtio-fs as the shared filesystem.
- **FR-004** The first test MUST be a non-agent workload that proves guest isolation with the checks in user story 1.
- **FR-005** Every component version MUST be pinned in one settings file.
- **FR-006** No step may run as the AWS account root user.

Identity for standard Kata pods

- **FR-007** The issuer for standard pods MUST be open-source SPIRE, signing from its own self-generated root with no upstream authority, at no recurring cost.
- **FR-008** The demo MUST run the standard Workload API socket path against a Kata pod and record the result, whether it fails or works.
- **FR-009** The demo MUST deliver an SVID to a Kata pod through a method that crosses the guest boundary, and MUST document what that method attests.
- **FR-010** SVIDs MUST have a lifetime of one hour or less and MUST renew without a pod restart.
- **FR-011** The demo MUST show, with the runc and Kata comparison in user story 2, that the SPIFFE ID is derived from pod attributes and not from the guest.
- **FR-012** The issuer MUST be replaceable. Requirements FR-008 to FR-011 MUST be written so that a later run can repeat them against Defakto.

Identity for Agent Substrate

- **FR-013** Agent Substrate MUST run on EKS, on Kubernetes 1.37 or later, where the certificate APIs it needs are served by default.
- **FR-014** Before any build work for story 3, a feasibility check MUST confirm on a live EKS cluster that `PodCertificateRequest` and `ClusterTrustBundle` are served and that a worker can obtain `/dev/kvm`. If the check fails, work on story 3 stops and the finding is recorded. No fallback outside EKS is in scope.
- **FR-015** Agent Substrate MUST run with its `microvm` sandbox class, which is a Kata guest on Cloud Hypervisor. QEMU is not available in Agent Substrate, so this is a fixed exception to FR-003.
- **FR-016** The demo MUST record the worker's identity and each actor's identity at create, after suspend, and after resume.
- **FR-017** The demo MUST record how the two trust domains relate, the cluster's and Agent Substrate's, and whether a verifier can trust both.

Security and cost

- **FR-018** The repository MUST contain a gap register that meets user story 4.
- **FR-019** A budget alert MUST exist before any resource is created.
- **FR-020** A session MUST end with a verified teardown, and a cluster MUST NOT be able to outlive its session unattended. The plan MUST name the mechanism.
- **FR-021** Network policy for the demo namespaces MUST default to deny.
- **FR-022** No account identifier, credential, or personal detail may be committed.

### Key entities

- **Node group.** Instance type, nested virtualization setting, label, taint.
- **Runtime class.** The Kubernetes name that selects Kata with QEMU.
- **Trust domain.** The name at the root of a SPIFFE ID, with one signing authority. This demo has at least two, the cluster's and Agent Substrate's.
- **Workload identity.** A SPIFFE ID plus the SVID that proves it. For a standard pod it names a namespace and a service account.
- **Worker identity.** The identity of an Agent Substrate worker pod, in the form `spiffe://cluster.local/ns/<namespace>/sa/<name>`.
- **Actor identity.** The identity of one actor, in the form `spiffe://substrate-actor.local/actor/<atespace>/<name>`. It names the logical actor and stays the same when the actor moves between workers.
- **Gap.** One row of the register, with evidence label and candidate control.

## Constraints established by research

These facts shape the plan. Sources are in [research.md](research.md).

1. **A Workload API socket does not cross into a Kata guest.** virtio-fs does not carry Unix domain sockets between host and guest, and SPIRE's Kubernetes attestor identifies a caller by its process ID on the node. A pod inside a guest has neither. SPIRE and Kata both have open or stale issues on this.
2. **Open-source SPIRE is the issuer.** Defakto was the first preference. It publishes no free tier, trial, or self-serve signup, and its Kubernetes install ships the same SPIFFE CSI driver, so it inherits constraint 1.
3. **SPIRE signs from a self-generated root at no cost** when no upstream authority is configured.
4. **Two delivery methods are candidates for Kata.** The cert-manager SPIFFE CSI driver writes certificate files, which virtio-fs can carry. A vsock proxy forwards the real Workload API into the guest and documents QEMU only. Neither has been tested here.
5. **In every method the guest is unattested.** Components outside the guest bind the identity to the pod, service account, or namespace. Evidence from the guest requires confidential computing hardware and an attestation service.
6. **Agent Substrate's microVM backend is Kata on Cloud Hypervisor only.** Release v1.1.0 ships two workers, `ateworker-gvisor` and `ateworker-microvm`. A proposal for a Kata shim worker that would have allowed QEMU was closed without merging in October 2026, because the shim has no checkpoint interface and could not suspend an actor. The microVM worker fetches its own Kata guest kernel and image and does not use the cluster's Kata install.
7. **Agent Substrate issues actor identities from its own certificate authority.** It does not use SPIRE or a Workload API. A helper outside the sandbox holds the actor's private key.
8. **Agent Substrate needs `PodCertificateRequest` and `ClusterTrustBundle`.** Kubernetes 1.37 serves both by default. On 1.36 they need feature gates on the control plane, which EKS does not let a customer set. EKS has offered 1.37 since October 2026. That EKS 1.37 serves both APIs is inferred and must be checked.
9. **Agent Substrate has code paths for EKS and no EKS guide.** Its source handles ECR credentials, EKS Pod Identity, and S3. An open issue reports credential provider paths that are specific to GKE.
10. **AWS Private CA is excluded.** It costs $50 to $400 a month.

## Initial gap register

Story 4 moves this table into its own file and updates the labels.

| # | Gap | Evidence | Candidate control |
|---|---|---|---|
| G1 | The standard SPIFFE socket delivery fails for Kata pods, so a platform that adopts Kata loses workload identity unless it changes delivery | Sourced | File delivery or a vsock proxy |
| G2 | The guest is not attested. A compromised node can obtain the SVID of any pod scheduled to it | Inferred | Confidential Containers with hardware attestation |
| G3 | File delivery generates the private key on the node and exposes it through a shared filesystem | Sourced | Short lifetime, memory-backed volume, node hardening |
| G4 | A vsock proxy is reachable by every Kata guest on the node and attests at pod level only | Sourced | One identity per node group, or per-guest vsock filtering |
| G5 | Standard pod identity names a service account, so replicas and restarts share one identity | Sourced | One service account per workload, or pod-scoped claims |
| G6 | Agent Substrate uploads snapshots as plaintext, and on S3 one node credential reads every actor's snapshot | Sourced | Per-actor encryption and credentials, both listed upstream as future work |
| G7 | Agent Substrate does not yet scrub a worker between actors | Sourced | Wait for upstream, or one actor per worker |
| G8 | Agent Substrate workers run as root with `SYS_ADMIN` and unconfined seccomp | Sourced | Dedicated node group, no shared tenancy on those nodes |
| G9 | Actor identities sit in a separate trust domain that SPIRE cannot attest | Sourced | Federation, or token exchange at the egress gateway |
| G10 | With nested virtualization, the node's own kernel enforces the guest boundary | Inferred | Bare metal nodes for higher assurance |

## Success criteria

- **SC-001** A Kata pod reports a kernel different from its node and a virtio-fs root filesystem.
- **SC-002** The socket delivery test against a Kata pod produces a recorded result that confirms or corrects constraint 1.
- **SC-003** A Kata pod authenticates to a verifier with an SVID, and a pod with another identity is rejected.
- **SC-004** The same pod specification receives the same SPIFFE ID under runc and under Kata.
- **SC-005** On EKS, an actor keeps one SPIFFE ID across a suspend and a resume on a different worker, while the worker identity differs.
- **SC-006** The gap register has no row without an evidence label, and every row touched by a completed story is marked measured or corrected.
- **SC-007** Total AWS spend for the feature stays under $15, and each session ends with an empty leftover report.

## Out of scope

- Agent workloads, model inference, and GPU.
- Confidential Containers and hardware attestation. The register names them as controls and does not build them.
- Bare metal nodes.
- Production hardening, high availability, and multi-cluster federation.
- Further Nitro Sandboxes work. The first-run results stay in the repository as a reference.

## Assumptions

- An IAM identity other than the root user is available, or the plan creates one.
- The Kata install procedure in the `kata-on-eks` repository is the starting point. It is unverified on a live cluster.
- One EKS cluster on Kubernetes 1.37 serves all three stories.
- The customer cannot change EKS control plane feature gates.
- Region choice follows instance availability and the absence of an AWS Config recorder, as in the first run.

## Decisions

| Date | Decision |
|---|---|
| 2026-12-15 | The issuer is open-source SPIRE. Defakto is a later comparison |
| 2026-12-15 | Agent Substrate runs on EKS. No fallback outside EKS |
| 2026-12-15 | Story 1 uses QEMU. Story 3 uses Cloud Hypervisor, because Agent Substrate supports no other hypervisor |

## Needs clarification

1. **Repository name.** `nitro-sandbox-eks-poc` no longer describes the content. Rename it, or keep it and treat Nitro as phase zero?

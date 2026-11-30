---
title: "Parallels capability evidence"
layout: default
---
# Parallels capability evidence

Current main tested at `141da07865f5310dea24fe57401f15029fec5cc1` on
Parallels Desktop 27.1.0 (58756), with Test Kitchen 4.2.1 and a local Ubuntu
24.04 ARM64 box. “Partial” means part of the shared scenario remains
unverified or depends on a draft. Earlier live results are identified separately.

<!-- markdownlint-disable MD013 -->

| ID | Result | Parallels evidence and remaining work |
| --- | --- | --- |
| IMG-01 | Partial | Local box import, SSH and cleanup passed live. Verify wrong-provider and wrong-architecture rejection before registration. |
| IMG-02 | Partial | The #32 URL template downloaded, booted and reached SSH with the proposed core URL support and #34. Released Kitchen still lacks the shared URL contract. #27 covers pinned catalogue downloads. |
| IMG-03 | Partial | Exact local manifest selection exists. Core owns constraints, updates and retention of the active version. |
| IMG-04 | Partial | Native ARM64 import passed. Verify incompatible and unavailable provider/architecture tuples through the common selector. |
| IMG-05 | Partial | #27 covers corrupt archives with a test HTTP server. Core owns credentials, redirects, proxies and catalogue fallback. |
| IMG-06 | Partial | Earlier #27 live runs checked cache reuse and lease release. Core owns cache listing, pruning and reporting. |
| IMG-07 | Partial on main; passed on the combined PRs | A live rerun with both proposed fixes passed without test-side MAC or IPv4 workarounds. Fresh imports received distinct VM IDs, SSH host keys and NIC MACs. Retry preserved both guests. Rebuilding Alpha changed only Alpha. |
| VM-01 | Partial | Live create and destroy passed, with distinct UUIDs during the two-guest run. Verify running versus stale status through core. |
| VM-02 | Gap | Implement provider halt/reload/reboot when core defines the operations. Verify disk retention and the supported hardware changes. |
| VM-03 | Gap | Startup can resume a guest. Public suspend/resume operations still need the shared contract and resumed-state evidence. |
| VM-04 | Partial | [Powered-off snapshot restore #24](https://github.com/test-kitchen/kitchen-parallels/pull/24) landed. Save, list and delete via the shared command remain open. Running-state restore is outside the advertised scope. |
| VM-05 | Partial | Separate instances passed live on Kitchen 4.2.1. A same-instance race probe on released core intercepted two different registration IDs before VM creation. The one-VM acceptance check still needs lifecycle coordination. [Core #2157](https://github.com/test-kitchen/test-kitchen/pull/2157) remains pending. |
| VM-06 | Partial | Live project scoping, running/stopped/missing results and unchanged state passed on Kitchen 4.2.1. Failed inventory remains fixture evidence. The provider-scoped host inventory command is pending in core. |
| VM-07 | Partial | Normal guest readiness passed live. [IPv4 #31](https://github.com/test-kitchen/kitchen-parallels/pull/31) covers exact-MAC lease selection. Verify a deliberately late guest and a timeout through Kitchen. |
| VM-08 | Partial | [Hardware #20](https://github.com/test-kitchen/kitchen-parallels/pull/20) verified CPU and RAM override combinations on ARM64. GPU and GUI mode are outside the advertised override set. |
| VM-09 | Partial | Additional disks are exposed. Verify separate disk ownership and cleanup with multiple guests before extending resize or media handling. |
| VM-10 | Partial | Live isolation and running-dependent snapshot protection passed on [draft #23](https://github.com/test-kitchen/kitchen-parallels/pull/23). The native stopped-dependent probe removed base disk references, but did not establish a successful boot after detach. The draft still conflicts with main and needs the core hook. |
| VM-11 | Gap | Verify whether guest hostname and graceful stop with a timeout can be offered reliably. |
| NET-01 | Partial | The new live run used separate direct addresses and the configured user and key through `kitchen exec`. Interactive login remains to be verified against the reference checklist. |
| NET-02 | N/A for the current Kitchen transport | The driver deliberately uses the guest IP for Kitchen SSH. Shared forwarding for guest services belongs to NET-03. A future forwarded SSH option would need the UTM endpoint and collision tests. |
| NET-03 | Partial | [Networking #25](https://github.com/test-kitchen/kitchen-parallels/pull/25) verified explicit Shared TCP forwarding and cleanup live. The driver rejects duplicate Shared TCP rules. Fixtures cover retry after an uncertain add and preserving foreign rules. Live occupied-listener handling is unverified. UDP, configurable bind and automatic allocation are unsupported. |
| NET-04 | Partial | #25 verified static Ubuntu IPv4 and Shared DHCP. A host-only peer and WAN isolation run is still needed. |
| NET-05 | Partial | #25 verified bridged SSH with an explicit key. Verify selected interface and address reporting. |
| NET-06 | Partial | IPv4 detection uses adapter identity. Multiple adapters, MAC uniqueness and per-adapter routing remain unverified. |
| NET-07 | Partial | The live run used a supplied key. Verify driver-managed key uniqueness and cleanup, plus agent and proxy behaviour where advertised. |
| NET-08 | Partial | [WinRM #26](https://github.com/test-kitchen/kitchen-parallels/pull/26) verified Negotiate on Windows 11 ARM64 via a loopback SSH tunnel, wrong-guest rejection and recovery. HTTPS certificate authentication has fixture coverage only. |
| NET-09 | N/A | The driver offers no remote sharing feature. |
| NET-10 | Partial | Live noninteractive command and correct-guest selection passed. Verify login, file contents and remote failure exit status. |
| GUEST-01 | Partial | Kitchen owns provisioner ordering and reruns. Apply the UTM shell-marker and deliberate failure sequence. |
| GUEST-02 | Partial | [Apache smoke suites #21](https://github.com/test-kitchen/kitchen-parallels/pull/21) and the Windows shell check provide starting evidence. Record the covered provisioner and guest combinations. |
| GUEST-03 | Partial | Kitchen owns hooks. The linked draft relies on the core lifecycle wrapper. Verify supported hook phases and a recorded failure. |
| GUEST-04 | Partial | Native shared folders exist. Verify read/write direction, ownership and behaviour after reboot. |
| GUEST-05 | Partial | Rsync uploads exist. Verify exclusions, repeat sync and the advertised deletion policy. |
| GUEST-06 | Gap | There is no provider first-boot seed workflow in the inspected implementation. Establish a guest/image contract before adding it. |
| GUEST-07 | N/A | Installer caching is outside the driver's advertised features. |
| GUEST-08 | Gap | Hostname and hosts-file changes and mount recovery still need evidence or a supported contract. |
| GUEST-09 | N/A | Native driver has no Vagrantfile generation. Typed provider settings are covered in their own rows. |
| TOOL-01 | Partial | Kitchen loaded both configs and targeted the selected instances in the live run. Verify failure output and effective config through the shared tooling. |
| TOOL-02 | Partial | Status and doctor exist. Check the effective endpoint and distinguish running from stale state. |
| TOOL-03 | Gap | No binary override or dry run confirmed. |
| TOOL-04 | Partial | Gem packaging and discovery exist. Follow the UTM isolated install, update, repair and uninstall checklist. |
| TOOL-05 | N/A | Registry publication and account administration belong to the registry. |
| TOOL-06 | N/A | No deployment integration is advertised. |
| TOOL-07 | N/A | Parallels is a single-backend driver. |
| TOOL-08 | N/A | No extension claims were identified. |

<!-- markdownlint-enable MD013 -->

## IMG-07 reusable-box identity

### Rerun with both proposed fixes

On 30 November 2026, the native run passed on Parallels Desktop 27.1.0
(58756), Test Kitchen 4.2.1 and Ubuntu 24.04 ARM64. The integration checkout
at `67bffb986e01fa483ee70b37383d22c4dbd6d434` combines the two fixes.
[NIC MAC PR][parallels-mac-pr] · [Static IPv4 PR][parallels-ip-pr]

The stopped template generated SSH host keys on guest startup. The two
imports used explicit Host-Only IPv4 addresses and ordinary Kitchen create.
The harness invoked native Parallels commands throughout. It applied no MAC
override, Tools restart, or host inventory substitution. It compared each
offered Ed25519 SSH key with the fingerprint read directly inside the VM.
UUIDs and fingerprints are abbreviated below.

During Alpha's rebuild, Parallels inventory reported only an IPv6 link-local
address while the guest itself had the requested static IPv4. Kitchen
continued through its normal IPv4 SSH readiness retries and connected.

<!-- markdownlint-disable MD013 -->

| Step | Guest | VM UUID | Ed25519 SHA-256 | NIC MAC |
| --- | --- | --- | --- | --- |
| Fresh import | Alpha | `f07fe813-a67` | `SHA256:5aTUObXNI` | `00:1c:42:08:dd:fc` |
| Fresh import | Beta | `a394c90e-cce` | `SHA256:7tiHbr78g` | `00:1c:42:a4:96:a8` |
| Create retry | Alpha | `f07fe813-a67` | `SHA256:5aTUObXNI` | `00:1c:42:08:dd:fc` |
| Create retry | Beta | `a394c90e-cce` | `SHA256:7tiHbr78g` | `00:1c:42:a4:96:a8` |
| Rebuild Alpha | Alpha | `a4808ae6-be3` | `SHA256:5YGg4wsEe` | `00:1c:42:76:94:db` |
| Rebuild Alpha | Beta | `a394c90e-cce` | `SHA256:7tiHbr78g` | `00:1c:42:a4:96:a8` |

<!-- markdownlint-enable MD013 -->

To exercise real create retries, the harness removed the disposable guests'
create-completion markers and retained their saved provider identities. After
the retries, both UUIDs, SSH host keys and MACs matched the first imports.
Destroying and creating Alpha again changed all three for Alpha. Beta kept
all three throughout. Cleanup restored the original VM inventory and Shared
NAT rules, removed the test Kitchen state, and preserved the checksums of
the input and exported archives.

Exported box SHA-256:
`49b13fbccab7587a2ca6f5648f75749b8c759083ce359c33a45ca70f0f36256c`

[parallels-mac-pr]: https://github.com/test-kitchen/kitchen-parallels/pull/33
[parallels-ip-pr]: https://github.com/test-kitchen/kitchen-parallels/pull/34

### Earlier run with test-side recovery

Passed on 30 November 2026 using Parallels Desktop 27.1.0 (58756), Test
Kitchen 4.2.1, driver commit `141da07865f5310dea24fe57401f15029fec5cc1`
and a disposable Ubuntu 24.04 ARM64 template.

The template was stopped and packaged after configuring the guest's SSH
service to generate missing host keys at startup and removing the template's
existing keys. DHCP gave neither the Shared nor Host-Only test template an
IPv4 address. The successful run used explicit Host-Only IPv4 addresses. The
template's temporary guest address override was removed before packaging.
An earlier export booted without SSH keys because validation ran first. The
final template generated missing keys before validating the SSH service.
The box inspection found no test host paths or embedded forwarding rules
in the VM configuration. Shared NAT rules stayed unchanged.
The parallel readiness attempt timed out. The identity comparisons used
the same exported archive and created the two instances sequentially.
Parallels Tools was restarted inside affected disposable guests when the
provider listed only IPv6 even though the configured IPv4 SSH endpoint
already worked.
Where native inventory still omitted IPv4, the test harness supplied the
address read directly from that disposable guest. UUIDs and fingerprints
were measured from the real VM and SSH endpoint.
The archive also carried a virtual NIC MAC that the two imports inherited.
The final run assigned each disposable import a fresh MAC after registration
and before boot. The live result therefore covers VM and SSH host-key identity
with isolated endpoints. Automatic NIC identity on import remains open.

The UUIDs came from Kitchen state. The SSH identities are SHA-256 fingerprints
of the Ed25519 host keys presented over each guest's SSH endpoint. The test
matched each offered key to the public host key read inside the named guest.
The table shows abbreviated values.

<!-- markdownlint-disable MD013 -->

| Step | Alpha VM UUID | Alpha SSH key | Beta VM UUID | Beta SSH key |
| --- | --- | --- | --- | --- |
| Fresh imports | `d1736927-a413-4e` | `SHA256:VxodtcmsJ` | `0229e5c2-4a27-45` | `SHA256:kYElFIkZb` |
| Create retry | `d1736927-a413-4e` | `SHA256:VxodtcmsJ` | `0229e5c2-4a27-45` | `SHA256:kYElFIkZb` |
| Rebuild alpha | `febbfb24-c968-4b` | `SHA256:HcguR7ldb` | `0229e5c2-4a27-45` | `SHA256:kYElFIkZb` |

<!-- markdownlint-enable MD013 -->

To exercise the driver on retry, the test removed only the disposable guests'
saved create-completion markers, leaving their recorded provider identities in
place. Kitchen invoked create on both again and reused both VMs. Destroying and
recreating alpha produced a new VM UUID and SSH host key. Beta kept both of its
identities. Final cleanup restored the original VM inventory and removed the
disposable Kitchen state. The input and exported archives retained their
respective checksums throughout the test.

Exported box SHA-256:
`7ba2040bbe1dd2f82a9a27dc0d1aca7d98d8670948bb837639c56606e82dae12`

## IMG-02 remote-box SSH

The live test combined Parallels #32 at
`e98abdec469bb2f2bb1e74a06c5ffd4e099e80d6` with the reviewed #34 IPv4 fix.
The combined provider checkout was
`fa8526f7b195a303a5bbec3c24f0aa472ecef657`. Test Kitchen core was #2163 at
`9420d5972d06b6e53e244ff1803c56abd1921e69`.

On Parallels Desktop 27.1.0, `kitchen doctor` made no HTTP request. A normal
`kitchen create` downloaded the Ubuntu ARM64 archive from a loopback URL
template, imported it, inserted a disposable SSH key and connected over an
explicit Host-Only IPv4 address. `kitchen exec` authenticated as `vagrant`
and returned `aarch64`. Destroy removed the test VM and Kitchen state and
restored the original inventory.
[Parallels URL #32](https://github.com/test-kitchen/kitchen-parallels/pull/32) ·
[Shared URL contract #2163](https://github.com/test-kitchen/test-kitchen/pull/2163)

## VM-05 creation and SSH identity

### Different instances on released Kitchen

Use two suites, one Ubuntu 24.04 ARM64 box, Shared networking and one
configured SSH user. Run `kitchen create alpha-parallel-linux`, confirm beta has
neither state nor a VM, and destroy alpha. Run
`kitchen create all --concurrency=2`. Compare saved provider UUIDs and SSH
hostnames. Through each Kitchen instance, write its name to the same path inside
the guest, then read back each expected name. Run
`kitchen destroy all --concurrency=2` and compare VM inventory and Kitchen state
to the pre-run baseline.

Kitchen owns targeting, scheduling and dispatch. Parallels owns UUID
registration, guest address discovery and VM cleanup. The live run verifies
concurrent Kitchen actions. The timing of the two hypervisor start calls was
outside this measurement.

The two guest boot IDs differed. Kitchen returned both expected marker values
through the configured `vagrant` SSH account.

### Two processes targeting one instance

Draft #23's regression test uses a forked create and a destroy. It shows that
the driver holds its instance lock before the first state file appears and
through the final state write. Destroy receives the saved create token and
removes the state. The test uses simulated driver actions and the draft's
earlier pinned lifecycle hook. The one-VM guarantee for two real create
processes remains unverified on both released Kitchen and the proposed managed
VM contract. [Draft regression test](https://github.com/test-kitchen/kitchen-parallels/blob/95b53c573b033cf83bde9718fde034d263920012/spec/parallels_spec.rb#L331)

The race is reproducible on Parallels main at
`141da07865f5310dea24fe57401f15029fec5cc1` with Kitchen 4.2.1. A test
barrier held two regular `kitchen create` calls until both had read empty state.
Both then reached the provider registration boundary with different UUIDs.
The fixture intercepted registration before either VM was created.

When the Parallels adapter uses the proposed contract, start two independent
Kitchen processes against the same fresh instance and overlap their create
attempts. Verify the lock is acquired before saved state is read, both callers
converge on one saved provider UUID, and the backend contains exactly one new
VM. Destroy the instance and check that the VM and its state are gone.

## VM-06 project status and provider inventory

On Parallels main, the released-core CLI fixtures query `kitchen list --live
--json` against simulated inventory. Running and confirmed missing are
distinct from a failed inventory command or malformed record, which produces
`unknown`. The fixtures check that the query preserves saved state.
[Diagnostics fixtures](https://github.com/test-kitchen/kitchen-parallels/blob/141da07865f5310dea24fe57401f15029fec5cc1/spec/diagnostics_spec.rb)

The live run on main at `141da07865f5310dea24fe57401f15029fec5cc1` used
Kitchen 4.2.1 and Parallels Desktop 27.1.0. Kitchen's create reached VM
registration and boot, then timed out waiting for static IPv4 readiness.
From the saved identity, `kitchen list --live --json` correctly reported
running, stopped, running again after a native start, and missing after
native deletion. It consistently showed the configured but absent instance
and excluded a separate disposable VM that was present in host inventory.
The status queries left the recorded state byte-for-byte intact. Cleanup
removed both disposable VMs and restored the original inventory.

When core exposes provider-scoped host inventory, verify that it includes
the external VM with its provider identity and live state. Parallels
supplies backend records. Core owns dispatch and presentation.

## NET-03 service forwarding

The driver installs an explicit Shared TCP rule and leaves Kitchen SSH on the
guest IP. Its fixed-port conflict check examines existing Shared TCP rules.
There is no live evidence that a collision with an unrelated macOS listener
preserves that service. The actual listener bind and reachability from a second
host are also unverified. UDP dispatch, configurable host bind and automatic
port selection are outside current support.

On main, the uncertain-add fixture records one add, then retries after a
simulated lost reply. The retry adopts the exact existing rule. Destroy
removes that rule and retains the foreign rule. A separate fixture preserves
cleanup state across unavailable or malformed inventory. The prior live run
verified removal of the exact temporary TCP rule.
[Networking fixtures](https://github.com/test-kitchen/kitchen-parallels/blob/141da07865f5310dea24fe57401f15029fec5cc1/spec/network_spec.rb#L111)

## Linked clones on #23

Tested draft head `95b53c573b033cf83bde9718fde034d263920012` with its exact CI
core pin `7fc81c995e2b432b18501e9e7009326840b221a9`. An unprepared disposable
Ubuntu snapshot let the first linked clone connect. The second reported the same
IPv4 address, and the driver refused to proceed to SSH. Both clones and the test
base were cleaned up. The draft already documents the need for a per-guest DHCP
identity.

On a fresh test base configured with Netplan `dhcp-identifier: mac` before
shutdown and snapshot, both clones reached SSH. The base and the two clones had
separate provider UUIDs and disk paths. Both clone disk descriptors pointed to
the base snapshot's disk image. Changing the marker in the first clone left the
second clone's marker intact. After Kitchen destroyed both clones, the snapshot
remained in the inventory. The base booted with its original marker and two
CPUs, verified through Parallels Tools. Its saved Kitchen SSH endpoint was stale
after the native restart, so that SSH command timed out. Kitchen then removed
the disposable base and its state.

The final run asserted the paths in both disk descriptors, saw three CPUs in
the first clone and two CPUs in the second, and confirmed separate guest marker
values. Parallels refused to delete the source snapshot while both dependent
clones were running and named a clone that had to be shut down. After clone
teardown, the source
snapshot remained present and the base booted with its original marker and two
CPUs. The run exited successfully and restored the original VM inventory.

With two stopped linked dependants, Parallels Desktop 27.1.0 accepted native
snapshot deletion. Both clone disk descriptors had referenced the base before
deletion and neither referenced it afterwards. The follow-up did not obtain a
successful Guest Tools command from the first detached clone, so guest boot
and data integrity after detach remain unverified. Both native probes removed
their disposable clones and base and restored the original inventory.

## Sequencing

- Keep VM-10 on #23 and image download coverage on #27. #23 currently conflicts
  with Parallels main. The original core lifecycle PR is closed. Core main and
  the latest release, v4.2.1, lack the hook. The draft pin works for verification.
  #27 has a different CI core pin from its earlier live run.
  [Core lifecycle PR](https://github.com/test-kitchen/test-kitchen/pull/2153)
- Different-instance creation and direct SSH identity passed on main without a
  driver change. Same-instance process coordination remains open under VM-05.
- The IMG-07 fix PRs have green CI and independent review. GitHub requires a
  distinct approving maintainer before an automatic squash merge can run.
  The main-branch rerun follows both merges.
  [NIC MAC #33](https://github.com/test-kitchen/kitchen-parallels/pull/33) ·
  [Static IPv4 #34](https://github.com/test-kitchen/kitchen-parallels/pull/34)
- A separate clean-host IMG-07 run still needs a Parallels host with a fresh
  installation. The recorded runs used disposable guests on an existing host.
- The proposed shared package helper at
  `5136c1485789d9c83eb8485b68ebe026cb25e33c` requires the exported guest's
  canonical architecture and accepts a `before_publish` callback for the final
  source check after tar and before atomic publication. Parallels still uses
  its current packaging path with released Kitchen. Integrate the helper
  against this core candidate while preserving that path.
  [Core package publication #2160](https://github.com/test-kitchen/test-kitchen/pull/2160)
  Host-only peer and WAN isolation (NET-04) is the next useful Parallels
  network check. Use its own PR if the check exposes a provider gap. Keep shared
  command work in core.

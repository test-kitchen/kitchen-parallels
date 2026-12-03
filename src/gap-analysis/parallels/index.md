---
title: "Parallels capability evidence"
layout: default
---
# Parallels capability evidence

The latest main verification used `40245f5ebaae66d5ff7f55840435c2e85b174c44`,
Parallels Desktop 27.1.0 (58756), Test Kitchen 4.3.0 and Ubuntu 24.04 ARM64.
“Partial” means part of the shared scenario remains unverified. Earlier runs
identify their own checkout and Kitchen version.

<!-- markdownlint-disable MD013 -->

| ID | Result | Parallels evidence and remaining work |
| --- | --- | --- |
| IMG-01 | Verified on main | Local ARM64 import and SSH passed. On Kitchen 4.3.0, wrong-provider and wrong-architecture archives failed metadata validation before registration. Teardown cleared their state. |
| IMG-02 | Verified for URL-template import on main with Kitchen 4.3.0 | Doctor made no download. Kitchen expanded the template, verified the supplied digest, booted the downloaded Ubuntu ARM64 box, reached it over SSH and restored inventory at teardown. Pinned catalogue fixtures remain separately covered. |
| IMG-03 | Partial | Exact local manifest selection exists. Core owns constraints, updates and retention of the active version. |
| IMG-04 | Verified for local catalogue checks | Kitchen checked the matching ARM64 archive's checksum. An amd64-only manifest returned the missing parallels/arm64 tuple on Apple Silicon and registered no VM. Native ARM64 import passed earlier. |
| IMG-05 | Partial | #27 covers corrupt archives with a test HTTP server. Core owns credentials, redirects, proxies and catalogue fallback. |
| IMG-06 | Partial | Earlier #27 live runs checked cache reuse and lease release. Core owns cache listing, pruning and reporting. |
| IMG-07 | Shared packaging and identity verified on main with Kitchen 4.3.0 | Retry preserved both guests' VM IDs, SSH host keys and MACs. Rebuilding Alpha changed only Alpha. Rebuilt Alpha reached SSH after a guest-to-host diagnostic ping. Automatic host-only readiness and a separate clean-host run remain open. |
| VM-01 | Partial | Live create and destroy passed, with distinct UUIDs during the two-guest run. Verify running versus stale status through core. |
| VM-02 | Gap | Implement provider halt/reload/reboot when core defines the operations. Verify disk retention and the supported hardware changes. |
| VM-03 | Gap | Startup can resume a guest. Public suspend/resume operations still need the shared contract and resumed-state evidence. |
| VM-04 | Partial | [Powered-off snapshot restore #24](https://github.com/test-kitchen/kitchen-parallels/pull/24) landed. Save, list and delete via the shared command remain open. Running-state restore is outside the advertised scope. |
| VM-05 | Verified on main with Kitchen 4.3.0 | Separate processes creating one instance finished with one running Parallels VM, one saved ID and working SSH. Destroy cleared the saved state and restored the VM inventory. |
| VM-06 | Partial | Live project scoping, running/stopped/missing results and unchanged state passed on Kitchen 4.2.1. Failed inventory remains fixture evidence. The provider-scoped host inventory command is pending in core. |
| VM-07 | Partial | Normal readiness passed earlier and #31 covers exact-MAC lease selection. The latest main probe reached a static IPv4 readiness timeout and cleaned up. A deliberately delayed successful readiness check remains unverified. |
| VM-08 | Partial | [Hardware #20](https://github.com/test-kitchen/kitchen-parallels/pull/20) verified CPU and RAM override combinations on ARM64. GPU and GUI mode are outside the advertised override set. |
| VM-09 | Partial on main; create-time disks verified with #33 and #34 | The two Ubuntu guests received separate blank 1 GiB and 2 GiB disks inside their own VM bundles. Destroying one removed only its disk. Resize and removable media remain outside the tested workflow. |
| VM-10 | Partial | Live isolation and running-dependent snapshot protection passed on [linked clones #23](https://github.com/test-kitchen/kitchen-parallels/pull/23). Stock Parallels accepted snapshot deletion with stopped dependants and removed disk references, but a previously bootable clone then entered UEFI setup. Safe detach is unverified. |
| VM-11 | Gap | Verify whether guest hostname and graceful stop with a timeout can be offered reliably. |
| NET-01 | Verified for direct Linux SSH on main | Kitchen used the saved direct IPv4 endpoint and configured user and supplied key. PTY login and noninteractive execution worked on 4.3.0. |
| NET-02 | N/A for the current Kitchen transport | The driver deliberately uses the guest IP for Kitchen SSH. Shared forwarding for guest services belongs to NET-03. A future forwarded SSH option would need the UTM endpoint and collision tests. |
| NET-03 | Partial | Native Shared TCP and UDP forwarding failed in the latest stock Parallels run. Earlier live Shared TCP forwarding and cleanup passed. [#41](https://github.com/test-kitchen/kitchen-parallels/pull/41) rejected an occupied TCP socket on Kitchen 4.3.0. [#45](https://github.com/test-kitchen/kitchen-parallels/pull/45) rejected an occupied UDP socket, then installed one UDP rule and retained the same VM and rule on retry. Teardown restored the original inventories. UDP replied directly, but both rule forms timed out from this Mac and a local Docker Linux client. Both UDP rules and the TCP control also timed out from a bridged LAN peer, although that peer reached a plain Mac UDP listener. The native CLI takes a source port without a bind address. [#47](https://github.com/test-kitchen/kitchen-parallels/pull/47) verified opt-in alternate TCP-port selection, stable retry after the requested port was released, and cleanup. |
| NET-04 | Partial | Static peer traffic and WAN isolation were verified using the fixes since merged in #33 and #34. On Kitchen 4.3.0, [#42](https://github.com/test-kitchen/kitchen-parallels/pull/42) completed a disposable static host-only create and SSH without a diagnostic ping. [#46](https://github.com/test-kitchen/kitchen-parallels/pull/46) covers a second observed Guest Tools error within the static setup deadline. A separate main run timed out before host-only DHCP supplied an IPv4 address. Two static guests passed SSH and peer traffic on one named private network on [#48](https://github.com/test-kitchen/kitchen-parallels/pull/48) plus [#49](https://github.com/test-kitchen/kitchen-parallels/pull/49). Guests on the default and named networks could reach their own host adapter but could not reach each other. [#50](https://github.com/test-kitchen/kitchen-parallels/pull/50) completed a static rebuild with working SSH and no manual intervention. DHCP timed out on both the default and the named Host-Only network. A stock Parallels control also saw no Offers in Host-Only or Shared mode. |
| NET-05 | Verified on #44, merged to main | On released Kitchen 4.3.0 and Parallels Desktop 27.1.0, [#44](https://github.com/test-kitchen/kitchen-parallels/pull/44) selected the explicit Ethernet bridge. Parallels VM inventory matched the requested host interface, and Kitchen reached the guest using a fresh SSH key and saved the DHCP IPv4 confirmed inside the guest. Destroy restored the original inventories. An unavailable interface was rejected before provider registration. |
| NET-06 | Verified for two adapters inherited from a box on main | Two concurrent imports had four distinct MACs, each matching the live guest interface. Kitchen SSH and the default route used the Shared adapter. Both guests reached each other through the separate Host-Only adapter. The fixture needed temporary management addressing and a guest boot intervention because DHCP was unavailable. Kitchen destroyed both guests and restored provider inventory. |
| NET-07 | Verified for Linux SSH on Kitchen 4.3.0 | Two URL-imported guests used distinct Kitchen-generated keys and independent cleanup. On Kitchen 4.3.0, an explicit key authenticated through a command proxy that recorded the saved guest IPv4 and SSH port. An isolated Linux client authenticated directly with its disposable agent and failed with the same agent emptied. Agent forwarding was absent by default and exposed the expected fingerprint when enabled. Password, authenticated HTTP CONNECT, and SSH gateway controls also passed. |
| NET-08 | Verified for Vagrant parity | [WinRM #26](https://github.com/test-kitchen/kitchen-parallels/pull/26) verified Negotiate on Windows 11 ARM64 via a loopback SSH tunnel, wrong-guest rejection and recovery. A disposable Windows ARM64 copy passed direct Windows OpenSSH PowerShell execution on Shared. A converted disposable Windows 11 Pro ARM64 guest established an authenticated RDP session with FreeRDP. The macOS RDP handoff passed with a saved-state fixture on Kitchen 4.3.0. Private-CA WinRM HTTPS is an optional core feature tracked in [#2176](https://github.com/test-kitchen/test-kitchen/pull/2176). |
| NET-09 | N/A | The driver offers no remote sharing feature. |
| NET-10 | Verified for Linux SSH on main | Kitchen 4.3.0 logged in over a PTY, transferred and ran a shell provisioner, and returned a host command failure reporting remote exit 23. |
| GUEST-01 | Verified for the Linux shell provisioner on main | Kitchen 4.3.0 completed the shell provisioner, surfaced an intentional failure, then succeeded on retry after its trigger was removed. |
| GUEST-02 | Partial | [Apache smoke suites #21](https://github.com/test-kitchen/kitchen-parallels/pull/21) and the Windows shell check provide starting evidence. Record the covered provisioner and guest combinations. |
| GUEST-03 | Verified for the tested Linux SSH hooks on main | Local and remote failures ran finally hooks. The remote failure skipped provisioning and preserved the last successful action. Recovery, verification and destroy completed. |
| GUEST-04 | Partial on main; native Linux shares verified with #33 and #34 | Read/write and read-only mounts behaved as configured. A guest reboot dropped the mount. Repeated Kitchen create remounted it and preserved host files. Custom mount options and ownership overrides remain unverified. |
| GUEST-05 | Partial | Rsync uploads exist. Verify exclusions, repeat sync and the advertised deletion policy. |
| GUEST-06 | Gap | There is no provider first-boot seed workflow in the inspected implementation. Establish a guest/image contract before adding it. |
| GUEST-07 | N/A | Installer caching is outside the driver's advertised features. |
| GUEST-08 | Gap | Hostname and hosts-file changes and mount recovery still need evidence or a supported contract. |
| GUEST-09 | N/A | Native driver has no Vagrantfile generation. Typed provider settings are covered in their own rows. |
| TOOL-01 | Verified with the local gem | Kitchen 4.2.1 generated the Parallels project, parsed list JSON, showed the effective box and network in diagnose, and recorded the missing tuple and wrong provider in the instance log. |
| TOOL-02 | Partial | Status and doctor exist. Check the effective endpoint and distinguish running from stale state. |
| TOOL-03 | Gap | No binary override or dry run confirmed. |
| TOOL-04 | Verified for local packages | An isolated gem home loaded 0.1.0 then a synthetic 0.1.1, recovered from a deliberate installed-file failure with gem pristine, and stopped discovering the driver after uninstall. Registry-backed updates remain open. |
| TOOL-05 | N/A | Registry publication and account administration belong to the registry. |
| TOOL-06 | N/A | No deployment integration is advertised. |
| TOOL-07 | N/A | Parallels is a single-backend driver. |
| TOOL-08 | N/A | No extension claims were identified. |

<!-- markdownlint-enable MD013 -->

## Test Kitchen 4.3.0 on Parallels main

The host ran Parallels Desktop 27.1.0 (58756). The driver checkout was
`40245f5ebaae66d5ff7f55840435c2e85b174c44` on main. The harness pinned
Test Kitchen 4.3.0 as an installed gem built from the official release
tag at `488e469a503aae15ec94ad674c50a24a4a5c7c22`. RubyGems did not
serve 4.3.0 during setup.
[Test Kitchen v4.3.0](https://github.com/test-kitchen/test-kitchen/releases/tag/v4.3.0)

- **VM-05** started two separate Kitchen processes against one disposable
  instance. Both completed. The host inventory contained one new running VM,
  one Kitchen state file held its UUID, and Kitchen SSH succeeded. Destroy
  cleared the state and restored the original inventory.
- **IMG-02** used a loopback HTTP server, a URL template and the archive's
  SHA-256. Doctor made no download. Create fetched the expanded URL and
  Kitchen SSH reported the configured guest user and `aarch64`. Teardown
  cleared state and restored the original provider inventory.
- **NET-07** reused that remote-box scenario. Two guests received distinct
  SSH keys with private files at mode `0600`. Destroy removed only the
  targeted guest's key, and Beta could still use Kitchen SSH after Alpha's
  destroy. Beta's destroy removed its key too.

- **IMG-01** rejected both a wrong provider and an explicit amd64 archive
  on the arm64 host before registering a VM. The negative runs left the
  inventory unchanged and destroy cleared the project state.
- **NET-01, NET-10, GUEST-01 and GUEST-03** reused one Linux guest. The
  configured user logged in with the supplied key in a PTY and ran commands
  noninteractively. The shell provisioner transferred a script and recorded
  `start,complete,start,failed,start,complete`. Kitchen reported remote
  exit 23. A local create hook failed before registration and a remote
  pre-converge hook failed before provisioning. Both finally hooks ran.
  Retry, verify and destroy completed and restored the host inventory.

- **IMG-07** exercised the shared publisher. Kitchen packaged a stopped,
  disposable Ubuntu ARM64 source as a private `0600` archive with
  `provider: parallels` and `architecture: arm64`. Its SHA-256 was
  `a3e4b9139477ed43c5a0f434ba3a31e5fe746db67e5fcb9fd308fa478946dbf9`.
  Host disk space prevented the first rebuild while the template VM was
  still present. After teardown, the same archive was reimported with the
  template VM absent. Both guests preserved their VM ID, Ed25519 host key
  and MAC on create retry. Rebuilding Alpha changed only Alpha. Rebuilt Alpha
  had its expected static IPv4 but established SSH after a guest-to-host
  diagnostic ping. Automatic host-only readiness remains open. Ordinary
  Kitchen create retries recovered transient Guest Tools errors during
  import. Teardown restored inventory and Shared NAT rules, cleared state
  and preserved the archive checksum.

## Released Kitchen archive, CLI and guest checks

The main baseline was `141da07865f5310dea24fe57401f15029fec5cc1` with
Test Kitchen 4.2.1 and Parallels Desktop 27.1.0 (58756) on Apple Silicon.
The archive probes used real local tar files and Kitchen's normal create
command. The wrong-provider archive failed metadata validation. The amd64
archive passed metadata validation and reached the missing `config.pvs`
diagnostic on main. An amd64-only manifest failed catalogue selection with
`No box matches fixture 1.0 (parallels/arm64)`. The host inventory stayed
unchanged through the negative cases and teardown cleared their state.
On the same released path, `kitchen box doctor --checksum --json` found
the matching ARM64 tuple and verified the archive checksum.

The same probe against architecture fix
`aeea7eb6f4685223bc43417d18822c2339c6ec79` rejected amd64 with
`Box architecture "amd64" does not match host architecture arm64`.
Parallels inventory remained unchanged. The regression uses a real archive
and intercepts registration, proving the matching and field-omitting cases
still reach the registration call.
[Local-box architecture #35](https://github.com/test-kitchen/kitchen-parallels/pull/35)

Ruby 3.4.13 installed the locally built driver into an isolated gem home
with the existing Kitchen 4.2.1 dependencies. A synthetic version increment
exercised upgrade and activation. `gem pristine` restored the installed
file checksum after deliberate damage, and Kitchen reported the missing
driver after both package versions were removed.

The disposable guest on main did not obtain IPv4 with host-only DHCP, and
the configured static retry timed out. The guest and hook scenarios reused
one Ubuntu 24.04 ARM64 VM on released Kitchen with the reviewed IPv4
candidate `5f85dfe54cdb5fd8a0626d9824389fb6aa5377f1`. No proposed core
changes were loaded. `kitchen login` reported the `vagrant` account and a
PTY. `kitchen exec` reported a remote exit of 23 and failed locally.
`kitchen converge` transferred and ran a shell file that wrote
`start,complete,start,failed,start,complete` across three attempts.
A local and a remote hook each produced an intentional failure. The
local failure prevented registration. The remote failure skipped
provisioning and preserved the last successful Kitchen action. Both
ran their finally hook. Recovery, verification and teardown completed,
and the provider inventory returned to its baseline.
[Static IPv4 #34](https://github.com/test-kitchen/kitchen-parallels/pull/34)

The NET-04 follow-up used the combined MAC and IPv4 branches at
`7fe4a27cbab774fda2da37de0e2ea03e8fd5c7c5` with the same released Kitchen.
Two host-only guests had separate VM IDs, static IPv4 addresses and NIC
MACs. Kitchen SSH reached both. Each guest received two ICMP replies from
its peer and received a network-unreachable error when it tried the same
external IPv4 TCP endpoint that the Mac reached. The first guest's SSH
connection succeeded after a Guest Tools diagnostic ping from that guest
to the host. The second guest needed no diagnostic ping. Automatic SSH
readiness on main and host-only DHCP remain open. Both guests were
destroyed and the original inventory was restored.
[MAC fix #33](https://github.com/test-kitchen/kitchen-parallels/pull/33)

## IMG-07 reusable-box identity

### Post-merge run on main

On 3 December 2026, Parallels main
`4ede53e8e9296f2980fe8753725f5f84033cc734` packaged a stopped Ubuntu 24.04
ARM64 source and reimported it with released Test Kitchen 4.2.1. The
archive SHA-256 was
`ec31626cbd7f0ef8a33c35171eaa740ca5b4bb8c3162db5c064835cc5d0533d7`.

Fresh Alpha and Beta had distinct VM IDs, Ed25519 host keys and adapter
MACs. The explicit create retry preserved all three values for both
guests. Destroying and rebuilding Alpha changed only Alpha. The probe
used configured static addresses and made no guest or host networking
changes outside Kitchen. A transient Tools error during import was
recovered by repeating ordinary Kitchen create. Teardown restored the
VM inventory and Shared NAT rules, cleared Kitchen state and preserved
the archive checksum. The run used an existing Parallels host.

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

The positive live run used core #2157 at
`a113db553393e80bb08b50f733a030aed786f4df` and a local Parallels integration
checkout at `19c2d6b0c7217ccfbb74c1927c9f9fc8471b2799`. It combined the
fixes from #33 and #34 with the lock in Parallels #23 and the symlink protection
used in UTM #23. Core took the provider lock before reading saved state.

Two independent `kitchen create alpha-img07` processes started together and
both exited successfully. Host inventory contained exactly one new running
VM, and the project's single state file named that UUID. A separate
`kitchen exec` reached the guest over SSH. `kitchen destroy` removed the VM
and its saved state and restored the original inventory. The local integration
does not establish support on released Kitchen.
Its local test suite passed all 58 cases against both Kitchen 4.2.1 and the
exact #2157 checkout.
[Core lifecycle #2157](https://github.com/test-kitchen/test-kitchen/pull/2157) ·
[UTM lock #23](https://github.com/test-kitchen/kitchen-utm/pull/23)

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

Native forwarding failed on the available Parallels host. Both protocols
passed the direct guest controls and failed through registered Shared NAT
rules. The independent-host result remains unverified.

Main supports an explicit Shared TCP rule and keeps Kitchen SSH on the guest
IPv4 address. The uncertain-add fixture confirms adoption of the exact rule
on retry. Teardown removes the owned rule and preserves foreign entries.

On released Test Kitchen 4.3.0 and Parallels 27.1.0, the reviewed stack rejected
occupied TCP and UDP sockets. The UDP run then installed one rule, retried
with the same VM and rule, and restored the original VM and NAT inventories
on teardown. The guest needed a guest-to-host ping to reach SSH in that run.
A controlled follow-up got the expected payload reply directly from the
guest. From the Parallels host, both the Kitchen VM-ID rule and a temporary
stock Parallels rule targeting the guest IPv4 timed out at the host loopback
and Wi-Fi addresses. Both rules were cleaned up, and the original NAT and VM
inventories were restored. Ingress from a separate host remains unverified.
The native forwarding command takes a source port without a bind address.
On [#47](https://github.com/test-kitchen/kitchen-parallels/pull/47), an occupied
TCP port triggered selection of an alternate from the explicit range. The
original listener still received a test message. After the requested port
was released, a separate Kitchen create kept the same VM and rule. Teardown
restored both inventories. An exhausted range is covered by a fixture.
The stack landed on main at `e2c31f1eb062f6e2a44bd2aa972f4426935a387d`.

[#41 TCP collision](https://github.com/test-kitchen/kitchen-parallels/pull/41)
and [#45 UDP forwarding](https://github.com/test-kitchen/kitchen-parallels/pull/45)

The local Docker Linux client received a UDP reply directly from the guest.
The same client got no reply through either the Kitchen VM-ID rule or the
native guest-IPv4 rule when sending to the Mac's Wi-Fi, Ethernet or Shared
adapter addresses. The guest logged the direct request and no forwarded
requests. A second run registered TCP and UDP at the same numeric port.
The Linux client read the guest's SSH banner directly. The native TCP
control and UDP rule both timed out on the Docker-to-host forwarding
path. These tests do not establish whether an independent LAN machine
can use the rules. All temporary rules and guests were removed.

A disposable Linux client bridged through the Mac's Ethernet adapter also
tested ingress from a distinct LAN address. It received a reply from a
temporary UDP listener bound to the Mac's Ethernet address. The Mac
received a reply directly from the Shared guest's UDP responder. From the
bridged peer, the Kitchen VM-ID rule, a stock UDP rule targeting the guest
IPv4, and the stock same-port TCP control all timed out. Parallels
reported the registered rules. The firewall listed Parallels and its NAT
helper as permitted, and no host firewall settings were changed.
Teardown restored the initial VM and NAT inventories. An independent
physical machine has still not been used.

A stock Parallels Desktop 27.1.0 run installed TCP and UDP rules for the
same host port, both targeting a disposable Linux guest. Direct TCP and
UDP echo succeeded. After both rules appeared in Parallels inventory,
macOS `netstat` showed no socket for the source port. TCP connections to
loopback and the Mac's Shared adapter were refused. UDP to those
addresses timed out. This reproduces the local forwarding problem without
Kitchen. The test removed both rules and restored the original VM and
NAT inventories.

## NET-04 host-only DHCP

Released Test Kitchen 4.3.0 on main
`40245f5ebaae66d5ff7f55840435c2e85b174c44` created a disposable
Linux VM in the default Host-Only network with no static address. Parallels
reported a configured IPv4 DHCP server and the guest reported carrier, but
the interface had no global IPv4 during the observation. Kitchen exhausted
the 65-second IPv4 deadline. A final guest-tools query failed, and teardown
restored both the VM and NAT inventories. A repeat with a guest-side trace
saw two DHCP Discovers and no Offer during a 25-second capture after a
client renew. Kitchen again timed out without
an IPv4 and teardown restored the original inventories. This establishes
that the client sent discovery packets. It remains unknown whether the
requests reached the Parallels DHCP service. A host capture on its
Host-Only bridge requires administrator access on this Mac.

A comparison on stack head `ffa4304b48db2ba2ee5453c9e7a07e10717718f8`
used an existing named Host-Only network with a configured IPv4 DHCP
server. The guest-side trace counted three Discovers and no Offer.
The Parallels host lease file had no entry matching the guest's MAC at
the check. A later change to the disposable guest's DHCP client identifier
was confirmed in its generated networkd configuration, but Kitchen still
timed out without IPv4. Teardown restored the original inventories and
preserved the named network configuration.

A stock Parallels Desktop 27.1.0 control booted the same disposable
Ubuntu 24.04 ARM64 VM first on default Host-Only and then on Shared,
using a fresh automatic MAC and DHCP in each mode. Both networks reported
configured DHCPv4 servers. The 25-second guest captures after a renew
counted three Discovers in Host-Only and four in Shared, with no Offers
and no global guest IPv4 in either mode. The control used `prlctl` and
guest tools directly. This reproduces the failure without Kitchen and
leaves open whether the requests reached the host DHCP service.
The test deleted the disposable VM, removed its temporary files and
confirmed the original provider VM and network inventories.

The original cached Ubuntu 24.04 ARM64 Parallels box also reproduced
the failure before repackaging. Stock Parallels sent the guest through
the same Host-Only and Shared comparison, with a fresh automatic MAC
for each mode. Each capture recorded four DHCP Discovers and no Offer.
Neither mode obtained a global IPv4 address. Cleanup again restored
the original provider VM and network inventories.

An adapter control selected Intel E1000e in the original disposable box
on default Host-Only. Parallels inventory confirmed the adapter type.
The guest sent three DHCP Discovers, received no Offer and obtained no
global IPv4 address. Cleanup restored the original inventories.

## NET-04 named private network

On stack head `1fc3de368b4dec029f6a4d3d3f793cf2d4219f52`, released Test
Kitchen 4.3.0 created two disposable Linux guests with static addresses
on one existing Parallels host-only network. Both provider adapters
reported the requested network ID. Kitchen SSH reached each guest, their
static addresses matched their saved hostnames, and they exchanged ICMP
both ways without a default route. The run needed no external retry or
guest-to-host ping. Destroy restored the VM, NAT and named network
inventories. DHCP remains open.

A follow-up on the same head put one static guest on the named network
and another on the default Host-Only network, with distinct subnets.
Each could ping its own host adapter and had no default route. Each
failed to reach the other guest, including with a temporary on-link
route to the peer. The default-network guest was then rebuilt at the same
address with a new VM ID. The guest owned its expected IPv4 and had an SSH
listener, but Kitchen was still waiting. One guest-to-host diagnostic ping
was followed by successful Kitchen SSH. This run does not establish
automatic SSH readiness after rebuild. The peer retained its identity,
and teardown restored both network configurations and the VM and NAT
inventories.

The repeat on [#50](https://github.com/test-kitchen/kitchen-parallels/pull/50)
at `cc25ca64fb831539c23d3d9a27a55396adcba3c7` passed both isolation
controls and the static rebuild on Test Kitchen 4.3.0. Kitchen rebuilt
the default-network guest at the same IP with a new VM ID, established
SSH in 18 seconds, and executed a command without a manual retry or
diagnostic ping. The named-network guest retained its identity, and
teardown restored both network configurations and the original inventories.

On merged main at `e2c31f1eb062f6e2a44bd2aa972f4426935a387d`
with Kitchen 4.3.0, three disposable guests used distinct MACs and
guest-managed secondary addresses in the same subnet. The two guests
on one named private network exchanged traffic in both directions.
The guest on the separate default Host-Only network stayed isolated
despite the overlapping subnet. Repeat create kept the saved identity.
Rebuilding one guest gave it a new VM ID and MAC, and Kitchen SSH
returned automatically. Its peer still cached the old MAC for the
secondary address. After flushing that one entry, peer traffic
resumed. Removing the other peer preserved cross-network isolation.
Teardown restored the original inventories.

A separate two-guest test on the same main commit primed the surviving
guest's neighbour cache for the Kitchen-managed static address. After
rebuild at that address, Kitchen SSH worked, the survivor reached the
rebuilt guest without intervention, and its neighbour entry showed the
new MAC. Teardown restored the original inventories.

## NET-05 explicit bridge

On `03198fa561406f3cd1dd9831b50e4c1eafd20ac4`, released Test Kitchen
4.3.0 created a disposable Linux guest on Parallels Desktop 27.1.0 with
`bridge_interface: en8`. VM inventory reported Thunderbolt Ethernet Slot 1,
which the Parallels network inventory mapped to that interface. The box
used a fresh fixture key with password and keyboard-interactive
authentication disabled. Kitchen SSH succeeded and `kitchen exec` confirmed
the saved hostname was the guest's DHCP IPv4 address. Destroy restored the
original VM and NAT inventories. The candidate remains in
[#44](https://github.com/test-kitchen/kitchen-parallels/pull/44).

## NET-06 inherited adapters and NET-07 SSH proxy

Parallels 27.1.0 and released Test Kitchen 4.3.0 ran these checks against
main at `40245f5ebaae66d5ff7f55840435c2e85b174c44`. Two concurrently
running imports of one disposable box each inherited a Shared adapter and
a Host-Only adapter. The four provider MACs were distinct and matched the
guest interfaces. The saved SSH addresses and default routes used the Shared
adapters. Both guests sent and received ICMP over their Host-Only adapters.
The fixture needed temporary management addresses and an SSH and user-session
boot intervention after its DHCP setup stalled. Guest-side test addresses
were assigned to the private adapters. This run verifies inherited adapter
identity and routing once addressed. The private network DHCP gap remains
under NET-04.

On the first import, Kitchen executed a command through its configured
`ssh_proxy_command` using an explicit fixture key. The proxy saw the
saved guest IPv4 and port 22.
Kitchen destroyed both guests and restored the initial VM and NAT inventories.

A separate Linux client used the 4.3.0 release tag
`488e469a503aae15ec94ad674c50a24a4a5c7c22` with the Parallels main driver
at `40245f5ebaae66d5ff7f55840435c2e85b174c44`. The disposable guest was
prepared with the networking stack. The isolated client used the saved
guest address directly and supplied no key file or password to Kitchen.
A command succeeded with the disposable key loaded into its agent.
By default, the guest saw no forwarded agent socket. With
`forward_agent: true`, the socket was present and `ssh-add -l` in the guest
reported the expected key fingerprint. Removing that key from the same agent
caused an authentication failure.
The guest, client and temporary private key were removed. The VM and NAT
inventories returned to their original state.

Two further isolated Kitchen 4.3.0 client runs used the same main driver.
The disposable guest accepted the configured password and rejected a wrong
one. A loopback HTTP CONNECT proxy rejected bad proxy credentials, accepted
the valid credentials for the saved guest endpoint, and returned the same
boot ID as the direct connection. The configured test credentials were absent
from the checked command output, proxy results, text logs and Kitchen state.

For the SSH gateway case, two Host-Only guests were created. A wrong gateway
user failed authentication. The valid gateway connected to the same target
boot ID as the direct command, and the target reported the gateway's IPv4 as
the SSH source. Cleanup removed both guests and restored the original
inventories.

## NET-08 Windows SSH and RDP

[WinRM #26](https://github.com/test-kitchen/kitchen-parallels/pull/26) verified
Negotiate through a loopback SSH tunnel with guest host-key verification.
Negotiate is also [Vagrant's default WinRM transport](https://developer.hashicorp.com/vagrant/docs/vagrantfile/winrm_settings).
With the Windows SSH and RDP results below, this verifies NET-08 for Vagrant
parity. The Negotiate path requires no custom CA.

A copy-on-write copy of the dedicated stopped Windows ARM64 fixture ran
on Parallels Desktop 27.1.0. The source and pending Windows VMs were left
untouched. The disposable copy used a static Shared IPv4 address and an
SSH firewall rule scoped to the Mac's virtual adapter. OpenSSH checked
the guest host key and ran a PowerShell command using the fixture key.
An earlier Host-Only attempt timed out before SSH authenticated.

The disposable guest's Remote Desktop service started, but the isolated
FreeRDP authentication-only client timed out. No authenticated RDP
session was verified in this run. A follow-up queried the Windows
registry and found `EditionID=CoreSingleLanguage` (Windows Home Single
Language). Microsoft documents that an RDP host needs a supported edition
such as Windows Pro. A disposable RDP-capable Windows guest is required
for the positive test. Separately, `kitchen login smoke-windows` on
Parallels main and Kitchen 4.3.0 used a saved-state fixture, and a
test stub captured the macOS `open` handoff. The generated RDP file
used the configured loopback address and RDP port, included the
username, prompted for credentials and contained no password. This
check exercised the CLI handoff without opening an RDP client.
[Microsoft Remote Desktop prerequisites](https://support.microsoft.com/en-gb/windows/experience/connectivity-networking/how-to-use-remote-desktop)

A separate disposable Windows 11 Pro ARM64 disk was converted to Parallels
and booted with NVMe. The guest reported `EditionID=Professional`. The test
installed the ARM64 VirtIO driver from the local Parallels installation
and used a static Shared address with the RDP firewall rule scoped to
the Mac's virtual adapter. FreeRDP authenticated through a temporary
loopback relay with the guest TLS certificate fingerprint pinned. Windows
reported an active `rdp-tcp#0` session for the test account. The RDP client
and VM were removed, the temporary files were deleted, and the original
Parallels VM inventory was restored.

All disposable guests and the leftover
timed-out test container were removed.

### Optional private-CA WinRM HTTPS

A fresh disposable Windows ARM64 copy configured a WinRM HTTPS listener and
client certificate mapping. The fixture's SSH forwarding policy was extended
only to guest loopback port 5986. Through that tunnel, curl validated the
listener with the temporary CA and received an HTTP response while offering
the client certificate. On Parallels main at
`40245f5ebaae66d5ff7f55840435c2e85b174c44`, Kitchen 4.3.0 reached the listener
during `kitchen create` but stopped with `unable to get local issuer certificate`
with peer verification enabled and `SSL_CERT_FILE` set to the temporary CA.
The bundled HTTPClient uses its own CA bundle and Kitchen 4.3.0 does not pass
WinRM's `ca_trust_path` option.

A fresh disposable copy on the same Parallels main passed `kitchen create`
and an authenticated PowerShell command via `kitchen exec` with peer
verification enabled and the temporary CA set through `ca_trust_path`.
The run used Ruby 4.0.9 and Test Kitchen core candidate
`05dcaaa0408bab4943641946cdc48976dea33547`
([core PR #2176](https://github.com/test-kitchen/test-kitchen/pull/2176)).
The test removed the disposable VM and restored the original provider
inventory. This optional HTTPS setup still needs the core change on a
released Kitchen version.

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
deletion and neither referenced it afterwards. In a follow-up with two
disposable clones, both guests booted before deletion and each wrote its own
UUID marker to disk. After deletion, the first clone entered the Parallels ARM
UEFI setup screen instead of booting Ubuntu. This prevented an in-guest
identity and data check after detach. Cleanup restored the original inventory.
The linked-clone documentation records the restriction and recovery
procedure.
[Linked-clone operator guidance](https://github.com/test-kitchen/kitchen-parallels/pull/23)

## Sequencing

- Parallels main includes linked clones and the snapshot restore lock.
  Test Kitchen 4.3.0 ships the lifecycle hook and passed the same-instance
  check on Parallels main. Test Kitchen 4.2.1 lacks that hook.
  [Core lifecycle #2157](https://github.com/test-kitchen/test-kitchen/pull/2157)
- The MAC and static IPv4 fixes are on main. Host-only DHCP and automatic SSH
  readiness still need evidence.
  [NIC MAC #33](https://github.com/test-kitchen/kitchen-parallels/pull/33) ·
  [Static IPv4 #34](https://github.com/test-kitchen/kitchen-parallels/pull/34)
- A separate clean-host IMG-07 run still needs a Parallels host with a fresh
  installation. The recorded runs used disposable guests on an existing host.
- Shared package publication is on Parallels main. It uses the shared core
  publisher for confirmed ARM64 metadata when available. The driver uses
  legacy publication for other CPU metadata and on released Kitchen 4.2.1.
  [Shared package #36](https://github.com/test-kitchen/kitchen-parallels/pull/36)

## Native shares, scratch disks and adapter identity

The live checkout `7fe4a27cbab774fda2da37de0e2ea03e8fd5c7c5`
combined both networking fixes before they landed. It used released Test Kitchen
4.2.1, Parallels Desktop 27.1.0 and two imported Ubuntu 24.04 ARM64
VMs. Prior attempts on main failed static IPv4 readiness.

- For NET-06, each VM reported one Ethernet adapter. Its guest MAC
  matched the adapter in Parallels inventory, and the two MACs differed.
  No live two-adapter archive was exercised.
- For GUEST-04, both guests read their own host marker from the native
  mount. The read/write guest wrote a marker visible on the Mac. The
  read-only mount rejected a write even as root. Initial mount modes
  were `rw` and `ro`, and the guest saw marker modes 0644 and 0444.
  A guest reboot left the mount absent, and repeating `kitchen create`
  remounted it with the previous data. Teardown preserved both host
  directories.
- For VM-09, Kitchen created 1 GiB and 2 GiB scratch disks with no
  filesystem signatures. Each image was inside its VM bundle. The
  read/write VM kept its UUID after reboot and repeated create.
  Both byte markers matched after the reboot and retry. Destroying the
  read/write VM removed its disk and left the second guest's marker
  readable. Final teardown cleared both VM bundles and restored the inventory.

## IMG-07 with the exact shared publisher

Provider candidate `387dd9c5846d07f004d01d4b2ac7ae80182955f6` used Test Kitchen
core #2160 at `5136c1485789d9c83eb8485b68ebe026cb25e33c` when available.
The released Kitchen path remains available. Parallels stages the clone
outside the shared publisher's temporary directory until unregistration
is confirmed. The driver reads ARM64 from the stopped clone's Parallels CPU
metadata and rechecks source provenance between tar and publication. A
fixture that changes provenance after tar leaves no archive.
[Provider #36](https://github.com/test-kitchen/kitchen-parallels/pull/36) ·
[Core publisher #2160](https://github.com/test-kitchen/test-kitchen/pull/2160)

The combined live checkout `408bc564db4c526a97abc100e54b648d72f64d44`
with the proposed MAC and IPv4 fixes published a
private `0600` archive from a disposable Ubuntu 24.04 ARM64 source on
Parallels Desktop 27.1.0 (58756). Its checksum was
`778d31c915b0ab0a0bb2c25359ebc6f2068e00f4ba78fc1bf5b86f002ab0ef21`.
The source reported `aarch64` over Kitchen SSH. The archive contained
one portable bundle and declared `parallels/arm64`. Two fresh reimports
booted over SSH and had distinct VM UUIDs, host keys and NIC MACs.
An initial check hit a transient Guest Tools error. The final reimport
run kept both guests' VM IDs, SSH host keys and MACs on create retry.
Destroy and recreate changed all three for Alpha and left Beta unchanged.
Rebuilt Alpha needed a repeated Kitchen create after a Guest Tools error.
Its SSH connection established after a guest-to-host diagnostic ping.
Automatic host-only readiness remains open. Teardown restored the host
inventory and Shared NAT rules, cleared Kitchen state and preserved the
published archive checksum.

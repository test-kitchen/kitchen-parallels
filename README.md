# kitchen-parallels

Run Test Kitchen against disposable Linux and Windows VMs on Parallels Desktop.
The driver uses `prlctl` on the Mac and Kitchen's SSH or WinRM transport.

## Requirements

- Ruby 3.1 or newer and Test Kitchen 4.2 or newer.
- Parallels Desktop with full CLI access in the current macOS user session.
- A prepared guest for the Mac's CPU architecture, with Parallels Tools and
  an account suitable for your provisioner. Linux uses shared networking and
  SSH. See the Windows guest and tunnel requirements below.
- Local disk space for each instance's VM files.

Run one instance at a time from a base image that shares its DHCP client ID
across copies. For concurrent instances, prepare the guest to obtain an address
using the NIC's MAC address or another unique DHCP client ID.

When Kitchen creates an imported VM with a cold boot, Parallels generates
fresh MAC addresses for its virtual NICs. Imports that resume a saved VM
state retain their existing MAC addresses. Use a shut-down template when
you need fresh addresses, and ensure any fixed-MAC guest profiles accept them.

## Install from this checkout

Run `bundle install` in this checkout to install Test Kitchen and the
provisioners for the Apache smoke tests. Set `TEST_KITCHEN_PATH` to use a
compatible local Test Kitchen checkout. To run the unit suite and require the
linked clone and lifecycle lock tests to be available, use a hook-enabled
checkout and run:

```sh
TEST_KITCHEN_PATH=/path/to/test-kitchen bundle install
TEST_KITCHEN_PATH=/path/to/test-kitchen REQUIRE_INSTANCE_LIFECYCLE=1 bundle exec rake test
```

Run `bundle exec rake test` with the released-core bundle to check the
compatibility path.

To use this driver from another project, add `kitchen-parallels` to its
Gemfile. Bundler installs a compatible Test Kitchen version.

## Use a box from disk or a mounted NAS

```yaml
driver:
  name: parallels

provisioner:
  name: shell
  command: uname -m

platforms:
  - name: ubuntu-24.04
    driver:
      box: /Volumes/nfs/bentox_boxes/ubuntu-24.04-202510.26.0-parallels-arm64.box
  - name: debian-12
    driver:
      box: /Volumes/nfs/bentox_boxes/debian-12-202510.26.0-parallels-arm64.box

suites:
  - name: default
```

Kitchen uses its SSH transport by default on Linux. For a Bento `.box`, the
driver installs a fresh SSH key for the `vagrant` user through Parallels Tools,
removes the known Vagrant bootstrap keys from that guest and keeps the private
key with the instance until destroy. Set `transport.ssh_key` or
`transport.password` to use explicit credentials, or set `insert_key: false`
to use the transport configuration as written. Standalone `.pvm` bundles and
registered VMs use your configured credentials by default.

Use only trusted, self-contained images. A `.box`
must contain one top-level `.pvm` bundle and a `metadata.json` declaring
`"provider": "parallels"`. If metadata includes an architecture, it must match
the catalogue architecture for the host (`arm64` or `amd64`). Legacy boxes
may omit it. A standalone `.pvm` directory also works as the
`box` value. To use a new image, put it on disk or mount its share, point
`box` at it, then run `kitchen create`. Kitchen extracts or copies the image
into its local `.kitchen` directory and registers that copy in Parallels.

To use an already registered VM, set `source_vm` to its name or UUID in place
of `box`. Shut down the registered source first. By default, Parallels creates
a full clone and Kitchen boots the clone.

### Linked clones from a snapshot

Set `source_snapshot` to opt in to a linked clone. Use a stopped, registered
source VM with self-contained disks and an existing snapshot taken while
the guest was shut down. Run `prlctl snapshot-list <source_vm>` to find the
snapshot UUID. The host needs a Parallels Desktop edition that supports linked
clones.

```yaml
driver:
  name: parallels
  source_vm: ubuntu-base
  source_snapshot: "{7b485669-5347-4592-809c-a9274908bc18}"
```

Use SSH credentials that work in the snapshot. A linked clone depends on the
source VM bundle and snapshot for its lifetime. Keep both in place and leave
the clone bundle in its Kitchen instance directory. Run `kitchen destroy`
before switching between full and linked clones or choosing a different
snapshot. Kitchen removes the clone and its files and leaves the source VM
and snapshot intact.

**Keep the backing snapshot until every dependent linked clone is gone.**
Stopping a clone does not make snapshot deletion safe. On Parallels Desktop
27.1.0, stock `prlctl snapshot-delete` accepted deletion with two stopped
dependants and removed their references to the source disk. A clone that
booted beforehand entered UEFI setup afterwards, and its data could not be
checked from the guest.

Delete linked instances with the hook-enabled `kitchen destroy` command and
confirm that no dependent VMs remain in Parallels before deleting the source
snapshot. If you need to keep a guest, make and test an independent full copy
or back up its data before removing the snapshot. Stock Parallels commands and
the Parallels UI bypass Kitchen, so its lifecycle lock cannot enforce this
restriction. The Kitchen Parallels command only restores snapshots.

If a backing snapshot has already been removed, stop automated retries and
preserve the source bundle, clone bundles and Kitchen state. Inspect the
recorded UUIDs and disk descriptors, then recover from an intact backup of
the source and clone chain or rebuild from a verified independent copy. Keep
the originals until the recovered guest boots and its data is verified.

Linked clones require Test Kitchen with the public
`Driver::Base#with_instance_lifecycle` hook proposed in
[Test Kitchen #2157](https://github.com/test-kitchen/test-kitchen/pull/2157),
including when tearing down
previously saved linked state. Test Kitchen 4.2.1 supports full clones and
box imports in projects without saved linked state. Kitchen loads all instances
before filtering by name, so keep using the hook-enabled version for the whole
project until all linked clones have been destroyed.

With a hook-enabled core, the driver locks each instance across action
selection, lifecycle hooks, and state changes. Use the same hook-enabled
version for every Kitchen process sharing the workspace. Keep the
`.parallels.lock` sidecar in place. The driver rejects recursive transitions
on the same instance from the same thread. A lifecycle hook must never start
and wait for another Kitchen process or thread targeting its locked instance.

If the saved UUID is absent from Parallels, Kitchen can recover the clone by
its generated name after verifying that its bundle is inside the instance
directory. If Kitchen cannot verify a linked clone registration, stop all Kitchen
processes using the workspace. Back up the instance state YAML and inspect
`prlctl list --all --json` and `prlctl list <uuid> --info --json` against
the saved UUID, generated name and bundle under `.kitchen/parallels-<token>`.
If you can verify the linked clone, restore its generated name in Parallels
and retry `kitchen destroy`. If its directory holds only unregistered
files, move the directory aside after confirming that no Parallels VM uses
it, then retry destroy. If ownership is unclear, preserve the state and
files for investigation.

`source_snapshot` requires `source_vm`. To use a box, omit
`source_snapshot` and let Kitchen import it, or register a disposable copy
as the source and take its snapshot first. Parallels detaches external disks
when creating the linked clone. If the guest needs an external disk to boot
or run, prepare a self-contained source before taking the snapshot. If the
installed edition lacks linked clone support, omit `source_snapshot` to
make a full clone of the stopped VM.

```sh
bundle exec kitchen create
bundle exec kitchen converge
bundle exec kitchen destroy
```

The optional `driver.ip_timeout` sets how long the driver waits for a guest
IPv4 address, in seconds. It defaults to 180. The transport readiness timeout is
configured separately with `transport.max_wait_until_ready`.
The driver checks the address reported by Parallels Tools first and uses
active Parallels DHCP leases for the VM's MAC address as a fallback.

Set `driver.cpus` for the number of virtual processors and `driver.memory`
for the memory in megabytes. Both accept positive integers. You can set them
independently, and the VM keeps the source image's setting for each option
you omit. If an imported image has a saved session and you specify either
option, Kitchen discards the imported copy’s saved session and boots it
with the requested hardware.

```yaml
driver:
  name: parallels
  cpus: 3
  memory: 2048
```

## Windows over WinRM

WinRM uses the loopback SSH tunnel described below. Leave `network_mode` unset
to inherit the source adapter, or set it to `shared` or `host-only`.
Use the Linux/SSH workflow for bridged mode, `static_ip` and `port_forward`.

On Apple silicon, install Windows 11 Pro from the
[Microsoft Arm64 ISO](https://www.microsoft.com/en-us/software-download/windows11arm64)
using the Windows 11 VM profile and shared networking. Disable host folder
sharing for the source, install Parallels Tools, and use dedicated local test
credentials. From an elevated Windows terminal, run
`sc.exe config WinRM start= auto` so the listener can start during clone boot.
Detach the ISO and shut Windows down before using the VM as a clone source.
Keep the source and all private keys local.

Use a stopped Windows 11 source VM supported by your Parallels Desktop version
and Mac architecture, with Parallels Tools, working guest IPv4 networking and
a dedicated account authorised for WinRM. Prepare the source with a WinRM
listener reachable on the guest's loopback interface. Block inbound WinRM on
the guest's network interfaces. For the smoke example, use HTTPS on guest port
5986, with a certificate trusted by the macOS Ruby installation and a subject
alternative name matching `127.0.0.1`. Enable WinRM certificate authentication
and map a dedicated client certificate to the guest account.

Kitchen connects to `127.0.0.1` on the Mac by default when you select
`transport.name: winrm`. The driver prints the clone's IPv4 address while
waiting for WinRM. It skips Linux SSH key insertion and rejects enabled
`driver.synced_folders` entries with WinRM. Use a separate local tunnel port
for each running clone. During create the driver writes a temporary marker
through Parallels Tools in the selected clone and checks for it over WinRM.
The WinRM account needs read access to the marker in ProgramData. If your shell configures HTTP proxies, include
`127.0.0.1` in its proxy bypass list.

1. From `examples/windows`, supply `KITCHEN_PARALLELS_WINDOWS_VM`,
   `KITCHEN_WINRM_CLIENT_CERT` and `KITCHEN_WINRM_CLIENT_KEY` in the environment.
   Use absolute paths to the PEM certificate and its private key. Keep
   `transport.no_ssl_peer_verification: false` explicit in your Kitchen
   configuration to verify the server certificate.
   Run `BUNDLE_GEMFILE=../../Gemfile bundle exec kitchen create`.

2. Open an SSH tunnel in a second terminal using the clone IP printed by Kitchen.
   The guest needs Windows OpenSSH Server, a trusted host key and a tunnel account
   permitted to forward to guest loopback. For example:

   ```sh
   ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:15986:127.0.0.1:5986 tunnel-user@CLONE_IP
   ```

   If SSH reports that the port is occupied, use a free port and update
   `transport.port` before retrying `kitchen create`.

3. Keep the tunnel open and run the following from `examples/windows`. Wait
   for `kitchen create` to succeed before running converge or verify.

   ```sh
   BUNDLE_GEMFILE=../../Gemfile bundle exec kitchen create
   BUNDLE_GEMFILE=../../Gemfile bundle exec kitchen converge
   BUNDLE_GEMFILE=../../Gemfile bundle exec kitchen verify
   BUNDLE_GEMFILE=../../Gemfile bundle exec kitchen destroy
   ```

After opening or replacing a tunnel, run `kitchen create` explicitly and wait
for it to succeed, including when recovering from a lost connection during
converge or verify. The driver reuses the same clone and checks its identity
again. Resume the failed command only after that check passes.
`kitchen destroy` also works after a failed WinRM connection. Close the tunnel
once the clone is destroyed.

### Run the live smoke locally

GitHub CI runs simulated WinRM lifecycle checks and validates the Windows
example on hosted Ubuntu. Run the real guest smoke on an Apple silicon Mac
with Parallels Desktop installed.

Set environment variables `KITCHEN_WINDOWS_BOX_URL` and
`KITCHEN_WINDOWS_BOX_SHA256` to a trusted archive and its independently
verified SHA-256. The script checks the archive before passing it to Kitchen,
checks the Windows ARM64 architecture in PowerShell, and destroys the guest
after either outcome. Keep the smoke host isolated from production networks and
credentials.

The Vagrant Cloud candidate is the
[Windows 11 ARM64 Parallels box](https://vagrantcloud.com/Sy3Omda/boxes/Windows11-Base/versions/202510.10.0/providers/parallels/arm64/vagrant.box).

The catalogue supplies no checksum. Use a separately authenticated digest
and confirm the image's WinRM certificate mapping and SSH configuration
before running the script. Provide the SSH username and independently
verified server public key as environment variables
`KITCHEN_SSH_USERNAME` and `KITCHEN_SSH_HOST_PUBLIC_KEY`. Provide the
client certificate, client key, server CA and SSH private key via
`KITCHEN_WINRM_CLIENT_CERT_PEM`, `KITCHEN_WINRM_CLIENT_KEY_PEM`,
`KITCHEN_WINRM_CA_PEM` and `KITCHEN_SSH_KEY_PEM`. The negative check
requires WinRM to fail with the tunnel closed before retrying with the
verified SSH tunnel.

```sh
BUNDLE_WITHOUT=development:smoke bundle install
BUNDLE_WITHOUT=development:smoke bash examples/windows/ci-smoke.sh
```

## VM networking

With no networking options, the VM keeps the image's adapter settings. Set
`driver.network_mode` to `shared`, `host-only` (private to the host and its
VMs), or `bridged` (the default host bridge). Explicit settings apply to the
image's first network adapter, `net0`. Use an image with one network adapter.
Bridged mode exposes the guest to the LAN as soon as it boots. Use an image
with secure SSH credentials already installed and set `insert_key: false`.
Set `driver.bridge_interface` (for example, `en0`) to select a host interface
listed as bridged by `prlsrvctl net list --json`. With no interface set,
Parallels picks the default bridge. Kitchen connects to the guest's IPv4
address and saves it as the instance hostname.

With host-only networking, set `driver.host_only_network` to select an
existing Parallels host-only network by name. Use the network ID from
`prlsrvctl net list --json`. Leave it unset to use the default Host-Only
network. Kitchen does not create or alter the named network.

For a static address, set `driver.static_ip` to an unused IPv4 address with a
CIDR prefix on the selected network. Start with a DHCP-configured image.
Static addressing requires Parallels Tools and guest support for applying its
IPv4 settings. On guests using Netplan with systemd-networkd, Kitchen writes
a Netplan override for the adapter to disable IPv4 DHCP and set the address.
Kitchen checks the address and prefix in the guest before connecting. For
example, on a host-only subnet with an address
reserved outside DHCP allocation:

```yaml
driver:
  name: parallels
  network_mode: host-only
  static_ip: 10.37.129.10/24
```

For a TCP port forward, set `driver.port_forward` to
`{ host_port: 22080, guest_port: 8080 }`. This selects shared networking when
no mode is supplied. The rule can expose the guest service to systems that
can reach the host port. Kitchen continues to use the guest IP for SSH.
TCP is the default. Set `protocol: udp` in the same map for a UDP service.
By default, Kitchen rejects a host port occupied by an IPv4 socket for the
selected protocol. To allow fallback, set `fallback_ports: [22081, 22090]`
in the forwarding map. Both endpoints are inclusive. Kitchen reports the
selected port and retains it even if the requested port later becomes free.
An exhausted range fails without adding a rule. Destroy removes the owned
rule. Parallels Shared NAT takes a source port without a host bind address. Multiple
forwards and IPv6 static addresses are outside these options. Destroy
and recreate an instance when changing its network configuration.

## Package a stopped instance

Shut down the guest without destroying the Kitchen instance, then run
`kitchen snapshot export INSTANCE` (`kitchen package INSTANCE` on older Core releases). Kitchen writes `INSTANCE.box` in the project root
and leaves the source VM registered and stopped. Use the resulting file as
`driver.box` in another instance. An existing output file is preserved.

Create a fresh instance from a reviewed `.box` archive. Set
`driver.package_source_sha256` to the SHA-256 digest of that exact archive
before creating the instance. Kitchen checks the digest during import.
Registered `source_vm` clones and direct `.pvm` imports lack this import
record.

Eject optical images completely and keep virtual hard disks inside the VM
bundle. Kitchen removes custom host shares and disables host sharing on the
export clone.

### SSH keys in exported boxes

Both local export and Cinc Boxes publication preserve operator-installed SSH
keys in the guest. Choose credentials intended for the box's consumers.

When Kitchen injected an SSH key, it boots an isolated export copy through
Parallels, removes the recorded public key from the guest account's
`~/.ssh/authorized_keys`, and verifies removal from that file before
archiving. The source keeps its SSH access. The guest needs working Parallels
Tools, and the export copy must have an empty snapshot inventory. A snapshot
could retain a previous copy of the generated key.

If Kitchen cannot establish the key history or verify removal, export fails.
For older instances with incomplete injection records, recreate with the
current driver or create an instance with `driver.insert_key: false` and
supply credentials through the SSH transport.

## Publish an instance to Cinc Boxes

With Test Kitchen 5, run `kitchen verify INSTANCE` and then
`kitchen publish INSTANCE`. Use a Linux ARM64 guest on Apple Silicon with
SSH. Use the same reviewed archive and SSH setup described under
[Package a stopped instance](#package-a-stopped-instance).

Set the publish destination and exact release version in the driver configuration.

```yaml
driver:
  name: parallels
  publish_url: https://boxes.example.org
  publish_box: team/ubuntu-24.04
  publish_version: "1.2.0"
```

Set `KITCHEN_CINC_BOXES_TOKEN` in the environment to a publishing token for
the target namespace. Kitchen requires HTTPS with a verified certificate for
publication. Set the destination before running `kitchen build INSTANCE`, which
recreates and verifies the instance, publishes the box, and destroys the
instance after successful publication.

Parallels needs the source to be stopped for a full clone. If the instance is
running, Kitchen shuts it down gracefully, clones it and restarts it before
creating and uploading the archive. A stopped instance stays stopped. Kitchen
tracks the source by its Parallels UUID and can recover its power state on a
later publish if the process was interrupted. With a generated SSH key, the
export copy briefly boots with its network adapters disabled. Kitchen
restores the adapter settings after shutting down the export copy.

Cinc Boxes makes published boxes available for download. Review the
[SSH key behaviour](#ssh-keys-in-exported-boxes) before publishing.

If the upload or release check fails, retry with the same destination, box and
version to reuse the archive held in the instance directory. Keep the same
verified instance for that retry. Kitchen checks the retained archive size and
SHA-256 against the original export before contacting the registry. If the
archive is missing or changed, choose a new release version. Use a new release version after verifying a
new revision.

Use the published box name and version with `driver.box_registry` pointing to
the registry origin and `driver.box` specifying the name and version. The
[smoke example](examples/publish/README.md) shows the local export and registry
round trips.

## Shared folders and disks

Add the options under the global driver to share them across platforms, or
under a platform's driver to configure that guest.

```yaml
driver:
  name: parallels
  synced_folders:
    - ["data/%{instance_name}", "/mnt/fixtures", {create: true, readonly: true}]
  additional_disks:
    - name: scratch
      size_gb: 4
```

The driver mounts native Parallels shared folders at the requested guest paths.
The optional YAML map supports `type: parallels`, `create`, `disabled`,
`readonly` and `mount_options`. The extra disks are blank and are deleted with
the VM. Format and mount them in the provisioner if your tests need a filesystem.
Destroy and recreate the instance to apply volume changes.

## Restore a snapshot

Use the exact instance name from `kitchen list`. Find its Parallels VM UUID in
`.kitchen/INSTANCE.yml` under `parallels_uuid`. Run
`prlctl list VM_UUID --info --json` and verify its registered name matches both
`parallels_name` and `kitchen-INSTANCE-TOKEN`, where `TOKEN` is the saved
`parallels_token`. Shut down the disposable guest before taking or restoring a
snapshot. Run these commands one at a time for the instance.

```sh
prlctl stop VM_UUID
prlctl snapshot VM_UUID --name baseline
prlctl snapshot-list VM_UUID --json
bundle exec kitchen-parallels restore INSTANCE SNAPSHOT_UUID
bundle exec kitchen create INSTANCE
```

Restore uses the saved VM UUID and checks the registered VM name against
Kitchen's ownership token. This works for Kitchen imports and full clones
whose registered names still match the state file. Linked clones are excluded.
The source VM and source box are untouched. Pass a snapshot UUID from that VM's inventory, with or
without braces. Running, paused and suspended VMs and snapshots taken while
the guest was running are outside this workflow.

Restoring rolls the guest disks and VM settings back to the selected snapshot.
Host files in shared folders retain their current contents. Kitchen checks the
snapshot inventory and rechecks VM ownership and power state before switching.
It clears the recorded lifecycle stage and address before attempting the switch,
so a failed or interrupted attempt may also leave those values cleared. A
successful restore confirms that the selected snapshot is current and the VM
is stopped. If the result is uncertain, check the snapshot inventory and VM
status before continuing. Once the restore is confirmed, `kitchen create`
starts the same VM and refreshes access before you use `kitchen exec` or
converge again. Keep the Kitchen state and any generated SSH key until you
destroy the instance.

## Rsync uploads

With `kitchen-sync` installed, set `transport.name: rsync`. It still uses
SSH and the key configured by the driver. The tested `kitchen-sync` 2.2.2.pre
requires `rsync` on both machines, an RSA identity in the host SSH agent and a
provisioner that opens SSH before uploading. With the shell provisioner, use
`script:` to run a script and `data_path:` to supply a directory to transfer.
Use the default SSH transport if you use the shell provisioner's single-command
mode. That mode can reach the upload step before opening a session.

## Using a shared box catalog

To select a named box, set `driver.box_manifest` or `KITCHEN_BOX_MANIFEST`,
then set each platform's `driver.box` to a map with `name` and an exact
`version`. The driver selects the provider and host architecture. Kitchen
copies the archive into its shared local cache and verifies it before import.
Subsequent imports reuse that copy. Set `KITCHEN_BOX_CACHE` or `driver.box_cache`
to choose a cache location. The driver keeps a lease until `kitchen destroy`
succeeds, so the prune preview protects archives used by active instances.

```sh
kitchen box list --manifest /Volumes/nfs/bentox_boxes/manifest.json --architecture arm64
kitchen box doctor --manifest /Volumes/nfs/bentox_boxes/manifest.json --name bento/ubuntu-24.04 --provider parallels --architecture arm64 --checksum
kitchen box prune --dry-run --provider parallels
```

Both commands accept `--json`. Doctor checks paths and sizes by default.
`--checksum` reads the contents of each selected archive. The commands work
outside a Kitchen project.

## Download a pinned remote box

Use a local catalog with an HTTPS `url` in place of `file`. Record the
archive's exact byte count and SHA-256 from a trusted source. Keep separate
entries for each version, provider and architecture you offer. For example,
the following catalog structure uses illustrative values for the URL, size
and digest.

```json
[
  {
    "name": "bento/ubuntu-24.04",
    "version": "202510.26.0",
    "provider": "parallels",
    "architecture": "arm64",
    "url": "https://boxes.example.org/ubuntu-24.04-202510.26.0-parallels-arm64.box",
    "bytes": 123456789,
    "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }
]
```

Point `driver.box_manifest` at the catalog and set `driver.box` to
`{ name: bento/ubuntu-24.04, version: "202510.26.0" }`. On create, Kitchen
streams the matching archive into its cache and checks its size and SHA-256
before Parallels imports it. Later creates reuse the verified cache entry.

To update, add the new version and its integrity values to the catalog, run
`kitchen destroy`, change the pinned version in `driver.box`, then run
`kitchen create`. Remote entries require a Test Kitchen release with URL
catalog support. Use `kitchen box doctor --checksum` to download and verify
remote entries. Filter by name, version, provider and architecture to check
a specific archive.

## Download a box from a URL

With a Test Kitchen release that supports box URLs, set a direct
`driver.box_url` on the platform or share a URL template across platforms:

```yaml
driver:
  name: parallels
  box_server: https://vagrantcloud.com
  box_namespace: bento
  box_url_template: "%{server}/%{namespace}/boxes/%{platform}/versions/%{version}/providers/%{provider}/%{arch}/vagrant.box"
platforms:
  - name: ubuntu-24.04
    driver:
      box_version: "202510.26.0"
```

A platform's direct URL overrides the template. To verify the Parallels
archive against a known digest, set the platform's `driver.box_sha256`.
The URL must identify a Parallels archive for the host architecture.

## Vagrant compatibility

The driver covers local boxes, Linux SSH bootstrap, native shared folders and
blank extra disks. These Vagrant features still need a separate implementation
or a different driver:

- Automatic discovery of boxes, versions and updates from Vagrant registries.
- Other hypervisors.
- Vagrantfile hooks, arbitrary
  provider customisation, Vagrant provisioning and guest environment settings.
- NFS, SMB and Vagrant rsync shared folders, host or guest tool management, and
  the Vagrant Chef cache options.

Kitchen tracks each disposable VM in its instance state. If `create` fails
after registration, retry it after fixing the cause or run `kitchen destroy`
to remove the failed instance and its local copy. Destroy the instance before
switching its source image or removing its `.kitchen` state.

## Status and diagnostics

Run `kitchen list --live` to see the state reported by Parallels for each
managed VM. Add `--probe` to check transport connectivity as well.
Run `kitchen doctor` to check host access and the configured VM source before
creating an instance. These checks read the provider and local configuration
without starting or modifying VMs.

## Apache smoke tests

Mount the NAS or set `KITCHEN_BOX_MANIFEST` to a manifest containing the
pinned Bento Ubuntu 24.04 box for your platform. Alternatively, set
`KITCHEN_PARALLELS_UBUNTU_BOX` to a local box archive. Install Cinc Workstation
with `cinc-cli` on `PATH` for the Cinc suite.

Run these commands from the driver checkout:

```sh
bundle install
bundle exec ruby examples/apache2/run.rb test cinc --destroy always
bundle exec ruby examples/apache2/run.rb test puppet --destroy always
bundle exec ruby examples/apache2/run.rb test ansible --destroy always
```

Each suite creates its own VM, provisions Apache, verifies the service is
enabled and returns HTTP 200, and destroys the VM. Cinc and Ansible also
check that a second apply makes no changes. Puppet and Ansible install their
runtimes from the Ubuntu package repositories before applying the examples.

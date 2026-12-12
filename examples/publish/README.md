# Parallels publication smoke test

Use Test Kitchen with the publish command and an Apple Silicon Mac running
Parallels Desktop. Copy `kitchen.yml` to two empty project directories, one for
the source and one for the consumer. Run the commands below from those projects
with the local driver and Core on your `kitchen` command.

## Verify the source

In the source project, run `kitchen verify publish-ubuntu-arm64`. Kitchen
downloads the pinned Ubuntu ARM64 box through its box cache, boots it, writes
a marker and checks it over SSH. The example uses the Vagrant demo SSH key
from your Vagrant home. Set `KITCHEN_DEMO_SSH_KEY` or `KITCHEN_DEMO_SSH_USER`
to override the guest credentials.

For a particular local source box, set `KITCHEN_DEMO_BOX_PATH` to its path and
`KITCHEN_DEMO_SOURCE_SHA256` to its digest before verification.

## Publish and create a fresh instance

Set `KITCHEN_DEMO_PUBLISH_URL` to the HTTPS origin of a disposable Cinc Boxes
registry or a registry with a test namespace. Set `KITCHEN_DEMO_BOX_NAME` to
the namespace and box name, `KITCHEN_DEMO_BOX_VERSION` to an unused exact
version, and `KITCHEN_CINC_BOXES_TOKEN` to the namespace publishing token.
Use a disposable guest and credentials for this test.

From the source project, run `kitchen publish publish-ubuntu-arm64` after
verification, or run the [Fish script](smoke.fish) with `publish` to execute
both commands. Kitchen reports the archive upload and release status.

Check that the source is reachable over SSH after publication, then shut it
down in Parallels Control Center before booting a copy on the same host.
In the consumer project, set `KITCHEN_DEMO_INPUT=registry` and unset
`KITCHEN_DEMO_BOX_PATH` so Kitchen resolves the published version.

```sh
kitchen create publish-ubuntu-arm64
kitchen exec publish-ubuntu-arm64 -c 'grep -Fx cinc-publish-smoke /var/tmp/kitchen-publish-marker'
```

For a registry with a local CA, set `SSL_CERT_FILE` for publication and
`KITCHEN_DEMO_CA_FILE` in the consumer project to the CA certificate.

## Export and boot a local box

With the source shut down, run `kitchen snapshot export publish-ubuntu-arm64`
in the source project. Point `KITCHEN_DEMO_BOX_PATH` in a fresh consumer project
at the resulting `publish-ubuntu-arm64.box`. Unset `KITCHEN_DEMO_SOURCE_SHA256`
and repeat the create and exec commands above.

Run `kitchen destroy publish-ubuntu-arm64` in each project after checking it.

## Joint acceptance with Core

Use one reviewed pair of Core and driver commits for the whole run. Record the
SHAs, source digest, VM inventory and Shared NAT rules before starting. Use
a disposable registry and independent fresh projects for each consumer.

For the generated-key case set driver.insert_key to true in the source, remove
the transport ssh_key setting and provision a disposable operator public key
alongside Kitchen's key. Keep the operator private key outside the guest.
Configure a failing local post_verify hook in the source suite. After the
marker check passes and the hook fails, run standalone kitchen publish and
confirm it refuses before any clone, archive or registry request. Check the
source marker over SSH. Remove the hook and run kitchen verify again.

Exercise a rejected upload and retry the same version, comparing the retained
archive digest with the published digest. Run the registry and local consumer
checks above with the operator key and key insertion disabled. Confirm that the
original generated key still works on the source and fails on each copy.
Use a separate unused version and project for kitchen build and confirm its
source disappears after successful publication. Destroy all owned guests,
compare the VM inventory, forwarding rules and source digest with the baseline,
and share one sanitised record of outcomes with Core #2219 and driver #55.
Omit tokens, signed URLs, private keys and raw state files.

# Parallels publication smoke test

Copy `kitchen.yml` into three separate empty project directories for the source,
local export and registry import. Use Test Kitchen with the publish command,
an Apple Silicon Mac with Parallels Desktop, a disposable Linux ARM64
Parallels `.box`, and its guest SSH credentials. Use credentials suitable for
an isolated test guest.

Start a disposable [Cinc Boxes registry](https://github.com/damacus/cinc-boxes)
with a namespace publishing token and an HTTPS origin. For a local CA, set
`SSL_CERT_FILE` for the publish process and `KITCHEN_DEMO_CA_FILE` for the
registry import to the CA certificate. Supply the matching HTTPS origin to the
registry so its upload and download links use that origin.

1. Set `KITCHEN_DEMO_PUBLISH_URL` to the registry origin and
   `KITCHEN_CINC_BOXES_TOKEN` to the namespace token. Set
   `KITCHEN_DEMO_BOX_NAME` and `KITCHEN_DEMO_BOX_VERSION` to a fresh release
   in the test namespace, or use the example defaults for a fresh local registry.
2. Set `KITCHEN_DEMO_SSH_KEY` to the guest key path and
   `KITCHEN_DEMO_SSH_USER` if the username differs from `vagrant`.
3. In the source directory, set `KITCHEN_DEMO_BOX_PATH` to the source box
   and `KITCHEN_DEMO_SOURCE_SHA256` to its digest. Run
   `kitchen verify publish-ubuntu-arm64` to write and check the marker.
4. Run `kitchen publish publish-ubuntu-arm64` while the source is running,
   then confirm it is still reachable over SSH.
5. Shut down the source gracefully to prevent duplicated DHCP identities on
   the same host. In the registry import directory, unset `KITCHEN_DEMO_BOX_PATH` and
   `KITCHEN_DEMO_SOURCE_SHA256`. Run `kitchen create publish-ubuntu-arm64`
   and then `kitchen exec publish-ubuntu-arm64 -c 'grep -Fx cinc-publish-smoke /var/tmp/kitchen-publish-marker'`.
   This downloads to a fresh cache and reads the marker from the guest.
   Destroy the registry import before booting the local export.
6. In the source directory, run
   `kitchen snapshot export publish-ubuntu-arm64`. In the local export
   directory, set `KITCHEN_DEMO_BOX_PATH` to the exported box. Run the
   same create and exec commands from step 5.
7. Run `kitchen destroy publish-ubuntu-arm64` in all three directories
   and stop the disposable registry.

# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsExport
      class SshKeys
        def initialize(inventory:, run:, guest:, snapshots:, log:, directory:, store:)
          @inventory = inventory
          @run = run
          @guest = guest
          @snapshots = snapshots
          @log = log
          @directory = directory
          @store = store
        end

        REMOVE_KEY = <<~'SH'.freeze
          set -eu
          cd -P "$HOME"
          [ "$(pwd -P)" = "$1" ]
          dir=.ssh
          keys=$dir/authorized_keys
          [ ! -L "$dir" ] || exit 1
          [ -e "$dir" ] || exit 0
          [ -d "$dir" ] && [ -x "$dir" ] && [ -r "$dir" ] || exit 1
          [ ! -L "$keys" ] || exit 1
          [ -e "$keys" ] || exit 0
          [ -f "$keys" ] && [ -r "$keys" ] || exit 1
          [ "$(stat -c %h "$keys")" -eq 1 ]
          umask 077
          temp=$(mktemp "$dir/kitchen-export-keys.XXXXXX")
          trap 'rm -f "$temp"' EXIT

          filter_keys() {
            awk -v key="$2" -v verify="$1" '
              function option_end(line, i, ch, quoted) {
                for (i = 1; i <= length(line); i++) {
                  ch = substr(line, i, 1)
                  if (ch == "\\" && substr(line, i + 1, 1) == "\"") i++
                  else if (ch == "\"") quoted = !quoted
                  else if (!quoted && (ch == " " || ch == "\t")) return i
                }
                return 0
              }
              function generated(line, fields, end) {
                sub(/^[ \t]+/, "", line)
                if (line ~ /^#/) return 0
                if (line !~ /^ssh-ed25519[ \t]/) {
                  end = option_end(line)
                  if (!end) return 0
                  line = substr(line, end)
                  sub(/^[ \t]+/, "", line)
                }
                split(line, fields, /[ \t]+/)
                gsub(/[[:space:]]/, "", fields[2])
                return fields[1] == "ssh-ed25519" && fields[2] == key
              }
              generated($0) { found = 1; next }
              { print }
              END { if (verify && found) exit 1 }
            ' "$keys"
          }

          filter_keys 0 "$2" > "$temp"
          if ! cmp -s "$temp" "$keys"; then
            cat "$temp" > "$keys"
          fi
          filter_keys 1 "$2" > /dev/null
        SH
        private_constant :REMOVE_KEY


        def recorded_export_keys(state, persisted)
          records = persisted[:parallels_injected_keys]
          known = state[:parallels_key_injected] == persisted[:parallels_key_injected] &&
            state[:parallels_injected_keys] == records
          if known && persisted[:parallels_key_injected] == true &&
              records.is_a?(Array) && !records.empty? && records.all? { |record| valid_export_key?(record) }
            return records
          end

          if known && persisted[:parallels_key_injected] == false && records.nil?
            key = File.join(@directory.call(state), "ssh_key")
            return [] unless [state, persisted].any? { |record| record[:parallels_generated_key] } ||
              File.exist?(key) || File.symlink?(key)
          end

          raise ActionFailed, "Cannot establish the SSH injection history for the Kitchen-injected SSH key. " \
            "Recreate the instance with the current driver or use driver.insert_key: false."
        end

        def valid_export_key?(record)
          return false unless record.is_a?(Hash)

          user, home, blob = record.values_at(:user, :home, :blob)
          user.is_a?(String) && !user.empty? && !user.match?(/[[:cntrl:]]/) &&
            home.is_a?(String) && home.start_with?("/") && !home.match?(/[[:cntrl:]]/) &&
            blob.is_a?(String) && blob.match?(%r{\AAAAAC3NzaC1lZDI1NTE5AAAAI[A-Za-z0-9+/]{43}\z})
        end

        def record_injected_key(state, user, arguments)
          uuid = state.fetch(:parallels_uuid)
          home = @guest.call(uuid, "runuser", "-u", user, "--", "/bin/sh", "-c",
            'cd -P "$HOME" && pwd -P', retry_invalid_job: true).strip
          record = { user: user, home: home, blob: arguments.last.to_s.split[1] }
          unless valid_export_key?(record)
            raise ActionFailed, "Cannot record the Kitchen-generated SSH key and guest account"
          end

          entries = state[:parallels_injected_keys] || []
          state[:parallels_injected_keys] = (entries + [record]).uniq
          state[:parallels_key_injected] = true
          @store.checkpoint(state)
          record
        end

        def scrub_export_keys(uuid, records, details)
          verify_no_export_snapshots(uuid)
          adapters = package_adapter_state(details)
          adapters.each { |device, enabled| @run.call("set", uuid, "--device-set", device, "--disable") if enabled }
          unless package_adapter_state(@inventory.stopped(uuid)) == adapters.transform_values { false }
            raise ActionFailed, "Could not isolate the Parallels export copy from the network"
          end

          @log.call("Removing the Kitchen-generated SSH key from the export copy.")
          @run.call("start", uuid)
          records.each do |record|
            @guest.call(uuid, "runuser", "-u", record.fetch(:user), "--", "/bin/sh", "-c",
              REMOVE_KEY, "kitchen-export-key", record.fetch(:home), record.fetch(:blob), retry_invalid_job: true)
          end

          @run.call("stop", uuid, timeout: 120)
          @inventory.stopped(uuid)
          adapters.each { |device, enabled| @run.call("set", uuid, "--device-set", device, "--enable") if enabled }
          unless package_adapter_state(@inventory.stopped(uuid)) == adapters
            raise ActionFailed, "Could not restore the Parallels export copy's network adapters"
          end

          verify_no_export_snapshots(uuid)
        end

        def verify_no_export_snapshots(uuid)
          return if @snapshots.call(uuid).empty?

          raise ActionFailed, "Cannot verify removal of a Kitchen-generated SSH key from an export copy containing snapshots"
        end

        def package_adapter_state(details)
          details.fetch("Hardware").each_with_object({}) do |(name, device), adapters|
            next unless name.match?(/\Anet\d+\z/)

            enabled = device["enabled"]
            unless [true, false].include?(enabled)
              raise ActionFailed, "Cannot verify Parallels network adapter state for #{name}"
            end

            adapters[name] = enabled
          end
        end
      end
    end
  end
end

# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsExport
      class Source
        def initialize(store:, inventory:, run:, directory:, log:, name:, keys:)
          @store = store
          @inventory = inventory
          @run = run
          @directory = directory
          @log = log
          @name = name
          @keys = keys
        end

        def verify_package_source(state)
          persisted = @store.read
          @keys.recorded_export_keys(state, persisted)
          digest = state[:parallels_package_source_sha256]
          provenance_keys = %i{parallels_token parallels_uuid parallels_name parallels_import parallels_package_source_sha256}
          if digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/) && state[:parallels_import] == true &&
              persisted.values_at(*provenance_keys) == state.values_at(*provenance_keys)
            return persisted
          end

          raise ActionFailed, "Cannot establish Parallels package source provenance. " \
            "Create a fresh instance from a reviewed .box archive with driver.package_source_sha256."
        end

        def verify_package_home(state, details)
          unless File.dirname(File.realpath(details.fetch("Home"))) == File.realpath(@directory.call(state))
            raise ActionFailed, "Could not confirm the Parallels VM belongs to the verified archive import"
          end
        rescue SystemCallError
          raise ActionFailed, "Could not confirm the Parallels VM belongs to the verified archive import"
        end

        def validate_publish_guest(details)
          hardware = details["Hardware"]
          cpu = hardware["cpu"] if hardware.is_a?(Hash)
          os = details["OS"].to_s.downcase
          return if cpu.is_a?(Hash) && cpu.values_at("type", "mode") == %w{arm 64} &&
            os.match?(/\A(?:linux|ubuntu|debian|fedora|centos|rhel|redhat|rocky|alma|suse|opensuse|kali|mint|oracle|arch|gentoo|manjaro|neon|elementary|popos|nixos|otherlinux)/)

          raise ActionFailed, "Parallels publication requires a Linux ARM64 guest over SSH"
        end

        def with_stopped_publish_source(state)
          uuid = state.fetch(:parallels_uuid)
          saved = @store.read
          saved[:parallels_publish_restart] = uuid
          @store.checkpoint(saved)
          stopped = false
          begin
            @log.call("Shutting down #{@name} temporarily for a full Parallels clone")
            @run.call("stop", uuid, timeout: 120)
            wait_for_publish_power_state(state, "stopped")
            stopped = true
            yield
          ensure
            restore_publish_source(state, shutdown_confirmed: stopped)
          end
        end

        def restore_publish_source(state, shutdown_confirmed:)
          saved = verify_package_source(state)
          uuid = state.fetch(:parallels_uuid)
          unless saved[:parallels_publish_restart] == uuid
            raise ActionFailed, "Cannot verify the Parallels source UUID for power recovery"
          end

          status = wait_for_publish_power_state(state, "running", "stopped")
          if status == "running" && !shutdown_confirmed
            @log.call("Parallels may still finish the shutdown. Retry publish to recover the source power state.")
            return
          end
          if status == "stopped"
            verify_package_home(state, @inventory.details(uuid))
            @run.call("start", uuid)
            wait_for_publish_power_state(state, "running")
          end
          saved.delete(:parallels_publish_restart)
          @store.checkpoint(saved)
        end

        def wait_for_publish_power_state(state, *expected)
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 120
          loop do
            vm = @inventory.list.find { |entry| entry["uuid"] == state[:parallels_uuid] }
            unless vm && vm["name"] == state[:parallels_name]
              raise ActionFailed, "Cannot verify the Parallels source VM for power recovery"
            end

            status = vm.fetch("status")
            return status if expected.include?(status)
            if status == "suspended" || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
              raise ActionFailed, "Parallels source VM did not reach #{expected.join(" or ")} (#{status})"
            end

            sleep 1
          end
        end
      end
    end
  end
end

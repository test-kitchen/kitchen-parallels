# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require_relative "cinc_boxes"

module Kitchen
  module Driver
    module ParallelsPublish
      def publish(state)
        registry = CincBoxes.new(url: config[:publish_url], box: config[:publish_box], version: config[:publish_version],
          token: ENV["KITCHEN_CINC_BOXES_TOKEN"])
        unless defined?(Box::Package) && instance.transport[:name].to_s == "ssh"
          raise ActionFailed, "Parallels publication requires Test Kitchen 5 and a Linux ARM64 guest over SSH"
        end

        with_instance_lifecycle do
          persisted = verify_package_source(state)
          restore_publish_source(state, shutdown_confirmed: false) if persisted[:parallels_publish_restart]
          unless persisted[:last_action] == "verify" && persisted[:last_error].nil? &&
              persisted.values_at(:instance_session_id, :last_action_id) == state.values_at(:instance_session_id, :last_action_id)
            raise ActionFailed, "Run kitchen verify successfully before publishing this Parallels instance"
          end

          recover_publish_clone(state, persisted[:parallels_publish_clone]) if persisted[:parallels_publish_clone]
          archive = publish_archive_path(state, registry.release_key)
          if File.symlink?(archive) || (File.exist?(archive) && !File.file?(archive))
            raise ActionFailed, "Invalid staged Parallels publication archive"
          end

          pending_archive = File.file?(archive)
          status = registry.prepare(resume: pending_archive)
          export_package(state, archive, publishing: true) unless pending_archive
          release = registry.publish(archive, active: status == "active") { |message| info(message) }
          File.unlink(archive)
          info("Published #{config[:publish_box]} #{config[:publish_version]} (parallels/arm64) to #{release}")
          release
        end
      end

      private

      def publish_archive_path(state, release_key)
        action_id = state[:last_action_id]
        unless Parallels::UUID.match?(action_id.to_s)
          raise ActionFailed, "Run kitchen verify again to record the revision for Parallels publication"
        end

        directory = instance_directory(state)
        prefix = "publish-#{release_key}-"
        basename = "#{prefix}#{action_id}.box"
        if Dir.glob("#{prefix}*.box", base: directory).any? { |pending| pending != basename }
          raise ActionFailed, "This release has a pending archive from a different verification. Set a new publish version."
        end

        File.join(directory, basename)
      end

      def record_publish_clone(state, name)
        saved = instance_state_file.read
        saved[:parallels_publish_clone] = { source_uuid: state.fetch(:parallels_uuid), name: name }
        checkpoint(saved)
      end

      def confirm_publish_clone(name, uuid)
        saved = instance_state_file.read
        record = saved.fetch(:parallels_publish_clone)
        unless record[:name] == name
          raise ActionFailed, "Cannot confirm the recorded Parallels publication clone"
        end

        record[:uuid] = uuid
        checkpoint(saved)
      end

      def recover_publish_clone(state, record)
        source_uuid = state.fetch(:parallels_uuid)
        unless record.is_a?(Hash) && record[:source_uuid] == source_uuid &&
            Parallels::UUID.match?(record[:name].to_s.delete_prefix("kitchen-package-")) &&
            record[:name].start_with?("kitchen-package-")
          raise ActionFailed, "Cannot verify the interrupted Parallels publication clone"
        end

        name = record.fetch(:name)
        clone_uuid = record[:uuid]
        if clone_uuid && (!Parallels::UUID.match?(clone_uuid.to_s) || clone_uuid.casecmp?(source_uuid))
          raise ActionFailed, "Cannot verify the interrupted Parallels publication clone UUID"
        end

        stage = File.join(instance_directory(state), name)
        if File.symlink?(stage)
          raise ActionFailed, "Cannot verify the interrupted Parallels publication directory"
        end

        registrations = package_vm_list.select { |entry| entry["name"] == name || entry["uuid"].casecmp?(clone_uuid.to_s) }
        if clone_uuid && registrations.any? && (registrations.size != 1 ||
            registrations.first.values_at("uuid", "name") != [clone_uuid, name])
          raise ActionFailed, "The interrupted Parallels publication clone registration changed"
        end

        if File.exist?(stage)
          if clone_uuid.nil? || !registrations.empty?
            unregister_package_clone(source_uuid, name, File.join(stage, "#{name}.pvm"), stop: true)
          end
          FileUtils.remove_entry_secure(stage)
        elsif !registrations.empty?
          raise ActionFailed, "The interrupted Parallels publication clone is registered but its staging directory is missing"
        end
        clear_publish_record(:parallels_publish_clone)
      rescue SystemCallError => e
        raise ActionFailed, "Could not recover the Parallels publication clone: #{e.message}"
      end

      def clear_publish_record(key)
        saved = instance_state_file.read
        saved.delete(key)
        checkpoint(saved)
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
        saved = instance_state_file.read
        saved[:parallels_publish_restart] = uuid
        checkpoint(saved)
        stopped = false
        begin
          info("Shutting down #{instance.name} temporarily for a full Parallels clone")
          prlctl("stop", uuid, timeout: 120)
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
          info("Parallels may still finish the shutdown. Retry publish to recover the source power state.")
          return
        end
        if status == "stopped"
          verify_package_home(state, package_vm_details(uuid))
          prlctl("start", uuid)
          wait_for_publish_power_state(state, "running")
        end
        saved.delete(:parallels_publish_restart)
        checkpoint(saved)
      end

      def wait_for_publish_power_state(state, *expected)
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 120
        loop do
          vm = package_vm_list.find { |entry| entry["uuid"] == state[:parallels_uuid] }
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

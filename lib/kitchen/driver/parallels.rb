# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "fileutils" unless defined?(FileUtils)
require "json" unless defined?(JSON)
require "kitchen"
require "kitchen/box/local_archive"
require "kitchen/box/source"
require "kitchen/box/ssh_bootstrap"
require "kitchen/state_file"
require "mixlib/shellout" unless defined?(Mixlib::ShellOut)
require "securerandom" unless defined?(SecureRandom)
require "shellwords" unless defined?(Shellwords)
require "time" unless defined?(Time.zone_offset)
require "tmpdir" unless defined?(Dir.mktmpdir)
require_relative "parallels/access"
require_relative "parallels/export_ssh"
require_relative "parallels/guest_ipv4"
require_relative "parallels/package"
require_relative "parallels/publish"
require_relative "parallels/volumes"
require_relative "parallels/network"

module Kitchen
  module Driver
    # Creates disposable VMs using the local Parallels Desktop CLI.
    class Parallels < Base
      kitchen_driver_api_version 2
      plugin_version "0.1.0"

      default_config :source_vm
      default_config :source_snapshot
      default_config :package_source_sha256
      default_config :publish_url
      default_config :publish_box
      default_config :publish_version
      default_config :box
      default_config :box_manifest
      default_config :box_cache
      default_config :ip_timeout, 180
      default_config :cpus
      default_config :memory
      default_config :insert_key do |driver|
        box = driver[:box]
        box.is_a?(Hash) || File.extname(box.to_s) == ".box" ||
          (box.nil? && (!driver[:box_url].nil? || !driver[:box_url_template].nil?))
      end
      default_config :synced_folders, []
      default_config :additional_disks, []

      default_config :network_mode
      default_config :bridge_interface
      default_config :host_only_network
      default_config :static_ip
      default_config :port_forward

      UUID = /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/i

      include ParallelsNetwork
      include ParallelsAccess
      include ParallelsExportSsh
      include ParallelsGuestIPv4
      include ParallelsPackage
      include ParallelsPublish
      include ParallelsVolumes
      include Box::Source

      def finalize_config!(instance)
        super
        if !lifecycle_hook_available? && instance_state_file.read[:parallels_snapshot]
          raise UserError, linked_clone_core_error
        end

        self
      end

      def with_instance_lifecycle
        directory = File.dirname(instance.state_path)
        FileUtils.mkdir_p(directory)
        lock_path = File.join(File.realpath(directory), "#{File.basename(instance.state_path)}.parallels.lock")
        held_locks = Thread.current.thread_variable_get(:kitchen_parallels_locks) || []
        if held_locks.include?(lock_path)
          raise ActionFailed, "Cannot run a nested Parallels lifecycle transition for #{instance.name}"
        end

        Thread.current.thread_variable_set(:kitchen_parallels_locks, held_locks)
        held_locks.push(lock_path)
        begin
          with_lifecycle_lock(lock_path) { yield }
        ensure
          held_locks.delete(lock_path)
        end
      end

      def create(state)
        validate_config
        validate_box_url if box_import_configured?
        if (config[:source_snapshot] || state[:parallels_snapshot]) && !lifecycle_hook_available?
          raise ActionFailed, linked_clone_core_error
        end

        volumes = volume_configuration
        network = network_configuration
        winrm = instance.transport[:name].to_s == "winrm"
        if winrm && (network[:static_ip] || network[:forward] || network[:mode] == "bridged")
          raise ActionFailed, "Parallels WinRM supports inherited, shared or host-only networking without driver.static_ip or driver.port_forward"
        end

        winrm_host = winrm_loopback_host(volumes) if winrm
        prepare_state(state, network)
        vm = find_vm(state)
        unless vm
          remove_port_forward(state)
          vm = create_vm(state)
        end
        state[:parallels_uuid] = vm.fetch("uuid")
        checkpoint(state)
        start_vm(vm, volumes, imported: state[:parallels_import], first_boot: state[:parallels_first_boot], network: network)
        checkpoint(state) if state.delete(:parallels_first_boot)
        guest_ip = discover_guest_ipv4(state[:parallels_uuid], network: network)
        state[:hostname] = winrm_host || guest_ip
        if winrm
          info("WinRM expects a loopback tunnel at #{winrm_host}:#{instance.transport[:port]} for Parallels guest #{guest_ip}")
          wait_for_winrm(state)
        else
          configure_ssh(state)
          instance.transport.connection(state).wait_until_ready
        end
        mount_shared_folders(state[:parallels_uuid], volumes[:folders])
        install_port_forward(state) if network[:forward]
      end

      def destroy(state)
        raise ActionFailed, linked_clone_core_error if state[:parallels_snapshot] && !lifecycle_hook_available?
        return unless state[:parallels_token]

        recover_publish_clone(state, state[:parallels_publish_clone]) if state[:parallels_publish_clone]
        remove_port_forward(state)
        vm = find_vm(state)
        if vm
          save_vm_uuid(state, vm) if state[:parallels_snapshot]
          uuid = vm.fetch("uuid")
          status = vm.fetch("status")
          if status != "stopped"
            begin
              prlctl("stop", uuid, status == "suspended" ? "--drop-state" : "--kill")
            rescue ActionFailed
              # prlctl can report a failed command after stopping the VM.
              raise unless find_vm(parallels_uuid: uuid)&.fetch("status") == "stopped"
            end
          end
          prlctl("delete", uuid)
        end
        remove_instance_directory(state)
        release_box_source(state)
      end

      def restore_snapshot(snapshot_id)
        snapshot_id = snapshot_id.delete_prefix("{").delete_suffix("}")
        raise ActionFailed, "Supply a Parallels snapshot UUID" unless UUID.match?(snapshot_id)

        with_instance_lifecycle do
          state_file = instance_state_file
          state = state_file.read
          if state[:parallels_snapshot]
            raise ActionFailed, "Snapshot restore requires a full clone or an imported VM"
          end

          uuid = state[:parallels_uuid]
          require_stopped_restore_vm(state)

          snapshots = snapshot_inventory(uuid)
          snapshot_key = snapshots.keys.find { |key| key.casecmp?("{#{snapshot_id}}") }
          raise ActionFailed, "Parallels snapshot #{snapshot_id} was not found for #{instance.name}" unless snapshot_key
          unless snapshots.fetch(snapshot_key)["state"] == "poweroff"
            raise ActionFailed, "Restore requires a powered-off snapshot and a shut down VM"
          end

          reset_restore_state(state_file, state) { switch_snapshot(state, snapshot_key) }
        end
      rescue SystemCallError, IOError => e
        raise ActionFailed, "Could not complete restore for #{instance.name}: #{e.message}"
      end

      def status(state)
        id = state[:parallels_uuid]
        unless id || state[:parallels_name]
          return status_report(false, "not_created", "No managed VM is recorded for this instance")
        end

        vm = find_vm(state)
        unless vm
          return status_report(false, "not_created", "Parallels has no matching managed VM", id)
        end

        id = vm.fetch("uuid")
        vm_state = vm.fetch("status")
        status_report(vm_state == "running", vm_state, "Parallels reports the VM as #{vm_state}", id)
      rescue ActionFailed => e
        status_report(nil, "unknown", e.message, id)
      end

      def doctor(_state)
        checks = [-> { vm_list }, method(:validate_config), method(:volume_configuration), method(:validate_source)]
        problems = checks.filter_map do |check|
          check.call
          nil
        rescue ActionFailed, UserError => e
          e.message
        end
        problems.each { |problem| warn(problem) }
        !problems.empty?
      end

      private

      def lifecycle_hook_available?
        Base.public_method_defined?(:with_instance_lifecycle)
      end

      def linked_clone_core_error
        "Parallels linked clones require Test Kitchen with Driver::Base#with_instance_lifecycle. " \
          "Use a hook-enabled Test Kitchen to create or destroy the linked clone."
      end

      def with_lifecycle_lock(lock_path)
        # Waiters must keep using the same inode after destroy removes state.
        File.open(lock_path, File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lock|
          raise ActionFailed, "Cannot lock Parallels instance #{instance.name}" unless lock.flock(File::LOCK_EX)

          yield
        end
      rescue Errno::ELOOP => e
        raise ActionFailed, "Cannot lock Parallels instance #{instance.name}: #{e.message}"
      end

      def require_stopped_restore_vm(state)
        uuid = state[:parallels_uuid]
        token = state[:parallels_token]
        managed_name = managed_vm_name(token)
        vm = find_vm(state) if UUID.match?(uuid.to_s) && UUID.match?(token.to_s) && state[:parallels_name] == managed_name
        unless vm && vm["name"] == managed_name
          raise ActionFailed, "No managed Parallels VM found for #{instance.name}"
        end
        unless vm["status"] == "stopped"
          raise ActionFailed, "Restore requires a powered-off snapshot and a shut down VM"
        end
      end

      def snapshot_inventory(uuid)
        output = prlctl("snapshot-list", uuid, "--json")
        return {} if output.strip.empty?

        snapshots = read_json(output, "prlctl snapshot-list")
        unless snapshots.is_a?(Hash) && snapshots.all? { |key, entry| valid_snapshot_entry?(key, entry) } &&
            snapshots.values.count { |entry| entry["current"] } <= 1
          raise ActionFailed, "Invalid snapshot inventory from prlctl snapshot-list"
        end

        snapshots
      end

      def valid_snapshot_entry?(key, entry)
        key.start_with?("{") && key.end_with?("}") && UUID.match?(key[1...-1]) &&
          entry.is_a?(Hash) && entry["state"].is_a?(String) && !entry["state"].strip.empty? &&
          [true, false].include?(entry.fetch("current", false))
      end

      def reset_restore_state(state_file, state)
        Dir.mktmpdir("parallels-restore-", File.dirname(state_file.path)) do |directory|
          pending_state = StateFile.new(directory, instance.name)
          pending_state.write(state.except(:last_action, :hostname))
          File.chmod(File.stat(state_file.path).mode & 0o777, pending_state.path)
          unless state_file.read == state
            raise ActionFailed, "Kitchen state changed during restore for #{instance.name}"
          end

          require_stopped_restore_vm(state)
          # Publish the reset before the switch so an interrupted restore cannot leave a stale address or stage.
          File.rename(pending_state.path, state_file.path)
          yield
        end
      end

      def switch_snapshot(state, snapshot_key)
        uuid = state.fetch(:parallels_uuid)
        prlctl("snapshot-switch", uuid, "--id", snapshot_key, "--skip-resume")
        current_key = snapshot_inventory(uuid).find { |_, entry| entry["current"] }&.first
        unless current_key&.casecmp?(snapshot_key)
          raise ActionFailed, "Snapshot #{snapshot_key} is not current"
        end

        require_stopped_restore_vm(state)
      rescue ActionFailed => e
        raise ActionFailed, "Could not confirm snapshot restore for #{instance.name}: #{e.message}"
      end

      def managed_vm_name(token)
        "kitchen-#{instance.name}-#{token}"
      end

      def status_report(live, state, message, id = nil)
        { live: live, state: state, source: "driver", resource_id: id,
          message: message, checked_at: Time.now.utc.iso8601 }
      end

      def box_import_configured?
        return box_configured? if respond_to?(:box_configured?, true)

        !config[:box].nil? || !config[:box_url].nil? || !config[:box_url_template].nil?
      end

      def validate_box_url
        return validate_remote_box_source("parallels") if respond_to?(:validate_remote_box_source, true)

        if !config[:box_url].nil? || (config[:box].nil? && !config[:box_url_template].nil?)
          raise ActionFailed, "Remote box URLs require a Test Kitchen release with box_url support"
        end

        false
      end

      def validate_box
        return if validate_box_url

        box = config[:box]
        case box
        when Hash
          manifest = config[:box_manifest] || ENV[Box::Catalog::ENV_KEY]
          manifest = File.expand_path(manifest, config[:kitchen_root]) unless manifest.to_s.empty?
          catalog = Box::Catalog.new(manifest)
          entry = catalog.find(name: box[:name], version: box[:version], provider: "parallels")
          Box::Cache.new(config[:box_cache]).validate_destination(catalog, entry)
          catalog.verify(entry)
        when String
          path = File.expand_path(box, config[:kitchen_root])
          validate_box_path(path)
        else
          raise ActionFailed, "driver.box must be a local path or a catalog selector"
        end
      end

      def validate_box_path(path)
        return if (File.directory?(path) && File.extname(path) == ".pvm" ||
          File.file?(path) && File.extname(path) == ".box") && File.readable?(path)

        raise ActionFailed, "driver.box must point to a readable local Parallels .pvm bundle or .box archive: #{path}"
      end

      def validate_source
        if !config[:source_vm].nil?
          find_source_vm
        elsif box_import_configured?
          validate_box
        end
      end

      def validate_config
        unless config[:source_vm].nil? == box_import_configured?
          raise ActionFailed, "Set either driver.source_vm or a box source (driver.box, driver.box_url or driver.box_url_template)"
        end

        snapshot = config[:source_snapshot]
        unless snapshot.nil?
          raise ActionFailed, "driver.source_snapshot requires driver.source_vm instead of driver.box" if config[:source_vm].nil?

          uuid = /[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}/i
          unless snapshot.is_a?(String) && /\A(?:#{uuid}|\{#{uuid}\})\z/.match?(snapshot)
            raise ActionFailed, "Set driver.source_snapshot to a snapshot UUID from prlctl snapshot-list"
          end
        end

        timeout = config[:ip_timeout]
        unless (timeout.is_a?(Integer) || timeout.is_a?(Float)) && timeout.finite? && timeout > 0
          raise ActionFailed, "driver.ip_timeout must be a positive number of seconds"
        end

        %i{cpus memory}.each do |key|
          value = config[key]
          next if value.nil? || (value.is_a?(Integer) && value > 0)

          raise ActionFailed, "driver.#{key} must be a positive integer"
        end
      end

      def prepare_state(state, network)
        importing = box_import_configured?
        snapshot = config[:source_snapshot]&.delete("{}")&.downcase
        if state[:parallels_token] && state[:parallels_import] != importing
          raise ActionFailed, "The Parallels source type changed. Run kitchen destroy before creating a new instance."
        end

        if state[:parallels_token] && state[:parallels_snapshot] != snapshot
          raise ActionFailed, "The Parallels source snapshot changed. Run kitchen destroy before creating a new instance."
        end

        if state[:parallels_token]
          unless (state[:parallels_network] || {}) == network
            raise ActionFailed, "The Parallels network configuration changed. Run kitchen destroy first."
          end

          return
        end

        state[:parallels_token] = SecureRandom.uuid
        # The name lets us recover if prlctl succeeds before the UUID is saved.
        state[:parallels_name] = managed_vm_name(state[:parallels_token])
        state[:parallels_import] = importing
        state[:parallels_snapshot] = snapshot if snapshot
        state[:parallels_network] = network unless network.empty?
        state[:parallels_key_injected] = false
        state[:parallels_uuid] = state[:parallels_token] if importing
        checkpoint(state)
      end

      def checkpoint(state)
        instance_state_file.write(state)
      end

      def instance_state_file
        StateFile.new(config[:kitchen_root], instance.name)
      end

      def save_vm_uuid(state, vm)
        uuid = vm.fetch("uuid")
        return if state[:parallels_uuid] == uuid

        state[:parallels_uuid] = uuid
        checkpoint(state)
      end

      def create_vm(state)
        if state[:parallels_import]
          state[:parallels_first_boot] = true
          checkpoint(state)
          import_box(state)
        else
          checkpoint(state) if state.delete(:parallels_uuid)
          clone_source(state)
        end
        find_vm(state) || raise(ActionFailed, "Parallels did not register #{state[:parallels_name]}")
      end

      def find_vm(state)
        registrations = vm_list
        return find_linked_clone(registrations, state) if state[:parallels_snapshot]

        registrations.find do |entry|
          if state[:parallels_uuid]
            entry.fetch("uuid") == state[:parallels_uuid]
          else
            entry.fetch("name") == state[:parallels_name]
          end
        end
      end

      def find_linked_clone(registrations, state)
        vm = registrations.find { |entry| entry.fetch("uuid") == state[:parallels_uuid] }
        vm ||= recover_linked_registration(registrations, state)
        return unless vm

        verify_linked_clone_directory(vm, state)
        vm
      end

      def recover_linked_registration(registrations, state)
        matches = registrations.select { |entry| entry.fetch("name") == state.fetch(:parallels_name) }
        return matches.first if matches.one?

        directory = instance_directory(state)
        if matches.empty? && !File.symlink?(directory)
          return unless File.exist?(directory)
          return if File.directory?(directory) && Dir.empty?(directory)
        end

        raise ActionFailed, "Cannot verify ownership of the Parallels linked clone in #{directory}. " \
          "See the README for manual recovery."
      end

      def verify_linked_clone_directory(vm, state)
        directory = instance_directory(state)
        uuid = vm.fetch("uuid")
        info = read_json(prlctl("list", uuid, "--info", "--json"), "prlctl list --info").first
        home = info&.fetch("Home", nil)
        return if home && File.extname(home) == ".pvm" && File.directory?(home) && !File.symlink?(home) &&
          File.directory?(directory) && !File.symlink?(directory) &&
          File.dirname(File.realpath(home)) == File.realpath(directory)

        raise ActionFailed, "Cannot verify ownership of Parallels VM #{uuid}. Expected its bundle in #{directory}."
      end

      def clone_source(state)
        vm = find_source_vm
        if config[:source_snapshot]
          clone_snapshot(vm.fetch("uuid"), state)
        else
          prlctl("clone", vm.fetch("uuid"), "--name", state[:parallels_name])
        end
      end

      def find_source_vm
        source = config[:source_vm]
        vm = vm_list.find { |entry| entry.fetch("uuid") == source || entry.fetch("name") == source }
        raise ActionFailed, "Parallels source VM #{source.inspect} was not found" unless vm
        unless vm.fetch("status") == "stopped"
          raise ActionFailed, "Shut down the Parallels source VM #{source.inspect} before cloning it"
        end

        vm
      end

      def clone_snapshot(uuid, state)
        snapshot = "{#{state.fetch(:parallels_snapshot)}}"
        directory = prepare_instance_directory(state)
        prlctl("clone", uuid, "--name", state[:parallels_name], "--linked", "--id", snapshot,
          "--dst", directory, "--detach-external-hdd", "yes")
      rescue ActionFailed => e
        raise ActionFailed, "Could not create a Parallels linked clone from snapshot #{snapshot.inspect}. " \
          "Check that it belongs to the stopped source VM and that your Parallels edition supports linked clones. #{e.message}"
      end

      def import_box(state)
        checkpoint(state) if state.delete(:parallels_package_source_sha256)
        info("Resolving the Parallels source box")
        source = box_source("parallels", state) { checkpoint(state) }
        validate_box_path(source)

        if config[:package_source_sha256] && File.extname(source) != ".box"
          raise ActionFailed, "driver.package_source_sha256 requires a .box archive"
        end

        info("Importing the Parallels source box")
        directory = prepare_instance_directory(state)
        bundle = if File.directory?(source)
                   destination = File.join(directory, File.basename(source))
                   command("/usr/bin/ditto", source, destination)
                   destination
                 else
                   import_archive(source, directory)
                 end
        unless File.file?(File.join(bundle, "config.pvs"))
          raise ActionFailed, "Parallels bundle is missing config.pvs: #{bundle}"
        end

        prlctl("register", bundle, "--uuid", state[:parallels_uuid], "--name", state[:parallels_name])
        if config[:package_source_sha256]
          prlctl("set", state[:parallels_uuid], "--sync-ssh-ids", "off")
          state[:parallels_package_source_sha256] = config[:package_source_sha256]
        end
      end

      def import_archive(source, directory)
        expected = config[:package_source_sha256]
        return unpack_box(source, directory) unless expected

        # Extract the same private copy whose bytes were verified.
        Dir.mktmpdir("source-", directory) do |staging|
          archive = File.join(staging, "source.box")
          FileUtils.cp(source, archive)
          unless expected.is_a?(String) && Digest::SHA256.file(archive).hexdigest == expected
            raise ActionFailed, "Parallels source archive does not match driver.package_source_sha256"
          end

          unpack_box(archive, directory)
        end
      end

      def unpack_box(source, directory)
        metadata = Box::LocalArchive.new(source, provider: "parallels").extract(directory) { |*arguments| command(*arguments) }
        if metadata.key?("architecture")
          architecture = metadata.fetch("architecture")
          host = Box::Catalog.host_architecture
          unless architecture == host
            raise ActionFailed, "Box architecture #{architecture.inspect} does not match host architecture #{host}: #{source}"
          end
        end

        bundles = Dir.glob("*.pvm", base: directory).map { |path| File.join(directory, path) }
        bundles.select! { |path| File.directory?(path) && !File.symlink?(path) }
        raise ActionFailed, "Expected one Parallels .pvm bundle in #{source}" unless bundles.one?

        bundles.first
      rescue Box::LocalArchive::InvalidBox => e
        raise ActionFailed, e.message
      end

      def prepare_instance_directory(state)
        remove_instance_directory(state)
        directory = instance_directory(state)
        FileUtils.mkdir_p(directory, mode: 0o700)
        directory
      end

      def instance_directory(state)
        token = state.fetch(:parallels_token)
        unless /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/.match?(token)
          raise ActionFailed, "Invalid Parallels instance ID in Kitchen state"
        end

        File.join(config[:kitchen_root], ".kitchen", "parallels-#{token}")
      end

      def remove_instance_directory(state)
        directory = instance_directory(state)
        FileUtils.remove_entry_secure(directory) if File.exist?(directory)
      end

      def start_vm(vm, volumes, imported:, first_boot:, network:)
        uuid = vm.fetch("uuid")
        status = vm.fetch("status")
        return if status == "running"

        if %w{suspended paused}.include?(status)
          return prlctl("resume", uuid) unless first_boot && (config[:cpus] || config[:memory])

          prlctl("stop", uuid, status == "suspended" ? "--drop-state" : "--kill")
        end

        settings = %w{--startup-view headless --shf-host off --smart-mount off}
        settings.push("--cpus", config[:cpus].to_s) if config[:cpus]
        settings.push("--memsize", config[:memory].to_s) if config[:memory]
        prlctl("set", uuid, *settings)
        configure_network(uuid, network)
        configure_hardware(uuid, volumes, imported: imported, first_boot: first_boot)
        prlctl("start", uuid)
      end

      def vm_list(**options)
        inventory = read_json(prlctl("list", "--all", "--full", "--output", "uuid,status,ip_configured,mac,name", "--json", **options), "prlctl list")
        unless inventory.is_a?(Array) && inventory.all? { |vm| vm.is_a?(Hash) && %w{uuid name status}.all? { |key| vm[key].is_a?(String) && !vm[key].empty? } }
          raise ActionFailed, "Invalid VM inventory from prlctl list: expected UUID, name and status for each VM"
        end

        inventory
      end

      def read_json(output, source)
        JSON.parse(output)
      rescue JSON::ParserError => e
        raise ActionFailed, "Invalid JSON from #{source}: #{e.message}"
      end

      def prlctl(*arguments, **options)
        command("prlctl", *arguments, **options)
      end

      def command(*arguments, timeout: 600)
        debug("Running #{arguments.inspect}")
        process = Mixlib::ShellOut.new(*arguments, timeout: timeout)
        process.run_command
        process.error!
        process.stdout
      rescue Mixlib::ShellOut::ShellCommandFailed, Mixlib::ShellOut::CommandTimeout, SystemCallError => e
        raise ActionFailed, e.message
      end
    end
  end
end

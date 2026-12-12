# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsExport
      class Clone
        def initialize(root:, store:, run:, directory:, inventory:, portable:, keys:, source:)
          @root = root
          @store = store
          @run = run
          @directory = directory
          @inventory = inventory
          @portable = portable
          @keys = keys
          @source = source
        end

        def with_bundle(state, disks, keys, running:)
          source_uuid = state.fetch(:parallels_uuid)
          name = "kitchen-package-#{SecureRandom.uuid}"
          stage = File.join(@directory.call(state), name)
          record_publish_clone(state, name)
          Dir.mkdir(stage, 0o700)
          bundle = File.join(stage, "#{name}.pvm")
          @removable = false
          clone = packaging_clone(source_uuid, name, bundle, disks, keys: keys) do
            if running
              @source.with_stopped_publish_source(state) { @run.call("clone", source_uuid, "--name", name, "--dst", stage) }
            else
              @run.call("clone", source_uuid, "--name", name, "--dst", stage)
            end
          end
          yield bundle, stage, clone
        ensure
          if @removable
            Archive.recover_copy(stage, @root)
            FileUtils.remove_entry_secure(stage)
            clear_publish_record(:parallels_publish_clone)
          end
        end

        def record_publish_clone(state, name)
          saved = @store.read
          saved[:parallels_publish_clone] = { source_uuid: state.fetch(:parallels_uuid), name: name }
          @store.checkpoint(saved)
        end

        def confirm_publish_clone(name, uuid)
          saved = @store.read
          record = saved.fetch(:parallels_publish_clone)
          unless record[:name] == name
            raise ActionFailed, "Cannot confirm the recorded Parallels publication clone"
          end

          record[:uuid] = uuid
          @store.checkpoint(saved)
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

          stage = File.join(@directory.call(state), name)
          if File.symlink?(stage)
            raise ActionFailed, "Cannot verify the interrupted Parallels publication directory"
          end

          registrations = @inventory.list.select { |entry| entry["name"] == name || entry["uuid"].casecmp?(clone_uuid.to_s) }
          if clone_uuid && registrations.any? && (registrations.size != 1 ||
              registrations.first.values_at("uuid", "name") != [clone_uuid, name])
            raise ActionFailed, "The interrupted Parallels publication clone registration changed"
          end

          if File.exist?(stage)
            if clone_uuid.nil? || !registrations.empty?
              unregister_package_clone(source_uuid, name, File.join(stage, "#{name}.pvm"), clone_uuid)
            end
            Archive.recover_copy(stage, @root)
            FileUtils.remove_entry_secure(stage)
          elsif !registrations.empty?
            raise ActionFailed, "The interrupted Parallels publication clone is registered but its staging directory is missing"
          end
          clear_publish_record(:parallels_publish_clone)
        rescue SystemCallError => e
          raise ActionFailed, "Could not recover the Parallels publication clone: #{e.message}"
        end

        private

        def clear_publish_record(key)
          saved = @store.read
          saved.delete(key)
          @store.checkpoint(saved)
        end

        def packaging_clone(source_uuid, name, bundle, disks, keys:)
          yield
          clone_uuid = package_clone_uuid(source_uuid, name, bundle)
          raise ActionFailed, "Parallels did not register the package clone" unless clone_uuid

          confirm_publish_clone(name, clone_uuid)
          details = @inventory.stopped(clone_uuid)
          unless @portable.package_disks(details) == disks
            raise ActionFailed, "The Parallels package clone is missing virtual hard disks"
          end

          @portable.scrub_package_sharing(clone_uuid, details)
          @keys.scrub_export_keys(clone_uuid, keys, details) unless keys.empty?
          details
        ensure
          begin
            unregister_package_clone(source_uuid, name, bundle, clone_uuid)
            @removable = true
          rescue ActionFailed, SystemCallError, ArgumentError => e
            raise ActionFailed, "Could not clean up the Parallels package clone #{name}. " \
              "Staging retained at #{File.dirname(bundle)}: #{e.message}"
          end
        end

        def unregister_package_clone(source_uuid, name, bundle, clone_uuid = nil)
          current = package_clone_uuid(source_uuid, name, bundle)
          if clone_uuid && current != clone_uuid
            raise ActionFailed, "The package clone registration changed"
          end

          clone_uuid = current
          return unless clone_uuid

          state = @inventory.details(clone_uuid)["State"]
          unless state == "stopped"
            @run.call("stop", clone_uuid, state == "suspended" ? "--drop-state" : "--kill")
            @inventory.stopped(clone_uuid)
          end

          @run.call("unregister", clone_uuid)
          if @inventory.list.any? { |vm| vm["uuid"].casecmp?(clone_uuid) || vm["name"] == name }
            raise ActionFailed, "The package clone is still registered"
          end
        end

        def package_clone_uuid(source_uuid, name, bundle)
          entries = @inventory.list.select { |vm| vm["name"] == name }
          return if entries.empty? && Dir.empty?(File.dirname(bundle))

          if entries.one?
            uuid = entries.first.fetch("uuid")
            unless uuid.casecmp?(source_uuid) || File.symlink?(bundle)
              home = @inventory.details(uuid).fetch("Home")
              return uuid if File.realpath(home) == File.realpath(bundle)
            end
          end

          raise ActionFailed, "Could not confirm ownership of the Parallels package clone #{name}"
        end
      end
    end
  end
end

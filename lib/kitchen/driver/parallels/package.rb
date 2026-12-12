# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "find" unless defined?(Find)
require "rexml/document" unless defined?(REXML::Document)

begin
  require "kitchen/box/package"
rescue LoadError => e
  raise unless e.path == "kitchen/box/package"
end

require_relative "inventory"
require_relative "portable_bundle"
require_relative "archive"
require_relative "source"
require_relative "clone"
require_relative "ssh_keys"
require_relative "instance_state"

module Kitchen
  module Driver
    module ParallelsPackage
      def package(state)
        output = File.join(config[:kitchen_root], "#{instance.name}.box")

        with_instance_lifecycle do
          record = export_source.verify_package_source(state)[:parallels_publish_clone]
          export_clone.recover_publish_clone(state, record) if record
          export_package(state, output)
        end
      end

      private

      def export_store
        ParallelsExport::InstanceState.new(instance: instance, file: instance_state_file)
      end

      def export_inventory
        ParallelsExport::Inventory.new(run: method(:prlctl), list_vms: method(:vm_list), parse: method(:read_json))
      end

      def export_keys
        ParallelsExport::SshKeys.new(inventory: export_inventory, run: method(:prlctl), guest: method(:guest_command),
          snapshots: method(:snapshot_inventory), log: method(:info), directory: method(:instance_directory), store: export_store)
      end

      def export_source
        ParallelsExport::Source.new(store: export_store, inventory: export_inventory, run: method(:prlctl),
          directory: method(:instance_directory), log: method(:info), name: instance.name, keys: export_keys)
      end

      def export_portable
        ParallelsExport::PortableBundle.new(run: method(:prlctl), inventory: export_inventory)
      end

      def export_clone
        ParallelsExport::Clone.new(root: config[:kitchen_root], store: export_store, run: method(:prlctl), directory: method(:instance_directory),
          inventory: export_inventory, portable: export_portable, keys: export_keys, source: export_source)
      end

      def export_package(state, output, publishing: false)
        unless state[:parallels_token] && state[:parallels_uuid]
          raise ActionFailed, "Create the Kitchen instance before packaging it"
        end

        persisted = export_source.verify_package_source(state)
        keys = persisted.fetch(:parallels_injected_keys, [])

        raise ActionFailed, "Package already exists: #{output}" if File.exist?(output) || File.symlink?(output)

        source = export_inventory.list.find { |vm| vm["uuid"] == state[:parallels_uuid] }
        allowed_states = publishing ? %w{stopped running} : ["stopped"]
        unless source && source["name"] == state[:parallels_name] && allowed_states.include?(source["status"])
          raise ActionFailed, "Shut down the managed Parallels VM before packaging it"
        end

        source_uuid = source.fetch("uuid")
        details = export_inventory.details(source_uuid)
        unless details["State"] == source["status"]
          raise ActionFailed, "Parallels VM #{source_uuid} changed power state before export"
        end

        export_source.validate_publish_guest(details) if publishing
        export_source.verify_package_home(state, details)

        disks = export_portable.package_disks(details)
        export_clone.with_bundle(state, disks, keys, running: source["status"] == "running") do |bundle, stage, clone|
          archive = ParallelsExport::Archive.new(runner: method(:command), verify: -> { export_source.verify_package_source(state) })
          export_source.verify_package_source(state)
          export_portable.validate_package_bundle(bundle)
          info("Operator-installed SSH keys are preserved in this box.")
          backup = File.join(bundle, "config.pvs.backup")
          File.unlink(backup) if File.file?(backup)
          cpu = clone.dig("Hardware", "cpu")
          if publishing || (defined?(Box::Package) && cpu.is_a?(Hash) && cpu.values_at("type", "mode") == %w{arm 64})
            archive.publish_shared_package(output, bundle)
          else
            archive.publish_legacy_package(output, bundle, stage)
          end
        end
        info("Packaged #{instance.name} to #{output}")
        output
      rescue Errno::EEXIST
        raise ActionFailed, "Package already exists: #{output}"
      rescue SystemCallError => e
        raise ActionFailed, "Could not package the Parallels VM: #{e.message}"
      end
    end
  end
end

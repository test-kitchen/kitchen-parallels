# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsExport
      class PortableBundle
        def initialize(run:, inventory:)
          @run = run
          @inventory = inventory
        end

        def package_disks(details)
          home = File.realpath(details.fetch("Home"))
          hardware = details["Hardware"]
          unless hardware.is_a?(Hash) && hardware.values.all?(Hash)
            raise ActionFailed, "Invalid Parallels hardware metadata"
          end

          if hardware.any? { |name, device| name.match?(/\Acdrom\d+\z/) && (device["state"] != "disconnected" || device["image"] != "") }
            raise ActionFailed, "Remove optical media from the Parallels VM before packaging"
          end

          unless details["External boot device"] == "" && details["Restore Image"] == "" &&
              hardware.keys.all? { |name| name.match?(/\A(?:cpu|memory|video|memory_quota|usb|(?:hdd|cdrom|net|sound)\d+)\z/) }
            raise ActionFailed, "Cannot verify portable Parallels hardware and boot devices"
          end

          disks = hardware.select { |name, _| name.match?(/\Ahdd\d+\z/) }
          if disks.empty?
            raise ActionFailed, "Cannot package a Parallels VM without a virtual hard disk"
          end

          disks.each_value do |disk|
            image = disk["image"]
            unless image.is_a?(String) && !image.include?("\0") && File.directory?(image) && File.realpath(image).start_with?("#{home}/")
              raise ActionFailed, "Cannot package a missing or external Parallels virtual hard disk"
            end

            validate_disk_extents(image)
          end
          disks.keys.sort
        end

        def validate_disk_extents(image)
          descriptor = File.join(image, "DiskDescriptor.xml")
          unless File.file?(descriptor) && !File.symlink?(descriptor)
            raise ActionFailed, "Cannot package a Parallels virtual hard disk without its descriptor"
          end

          document = REXML::Document.new(File.read(descriptor))
          extents = document.elements.to_a("Parallels_disk_image/StorageData/Storage/Image")
          return if !extents.empty? && extents.all? { |extent| local_disk_extent?(image, extent.elements["File"]&.text) }

          raise ActionFailed, "Cannot package a Parallels virtual hard disk with missing or external extents"
        rescue REXML::ParseException
          raise ActionFailed, "Cannot read the Parallels virtual hard disk descriptor"
        end

        def local_disk_extent?(image, extent)
          return false unless extent && !extent.include?("\0") && File.basename(extent) == extent && extent.end_with?(".hds")

          path = File.join(image, extent)
          File.file?(path) && !File.symlink?(path) && File.size?(path)
        end

        def scrub_package_sharing(uuid, details)
          shares = details["Host Shared Folders"]
          raise ActionFailed, "Invalid Parallels host share metadata" unless shares.is_a?(Hash)

          (shares.keys - ["enabled"]).each { |share| @run.call("set", uuid, "--shf-host-del", share) }
          @run.call("set", uuid, "--shf-host", "off", "--shf-host-defined", "off", "--shf-host-automount", "off",
            "--shared-profile", "off", "--smart-mount", "off", "--shared-cloud", "off", "--sync-ssh-ids", "off")

          settings = @inventory.details(uuid)
          unless settings["Host Shared Folders"] == { "enabled" => false } &&
              settings["Host defined sharing"] == "Off" &&
              ["Shared Profile", "SmartMount"].all? { |key| settings[key].is_a?(Hash) && settings[key]["enabled"] == false } &&
              settings.dig("Miscellaneous Sharing", "Shared cloud") == "off" &&
              settings.dig("Advanced", "Public SSH keys synchronization") == "off"
            raise ActionFailed, "Could not verify that Parallels host sharing was disabled"
          end
        rescue TypeError
          raise ActionFailed, "Invalid Parallels host share metadata"
        end

        def validate_package_bundle(bundle)
          config_path = File.join(bundle, "config.pvs")
          unless File.directory?(bundle) && File.file?(config_path) && File.size?(config_path)
            raise ActionFailed, "Parallels package clone is missing config.pvs"
          end

          Find.find(bundle) do |path|
            entry = File.lstat(path)
            unless entry.directory? || entry.file?
              raise ActionFailed, "Unsafe file in Parallels package clone: #{path}"
            end
          end
        end
      end
    end
  end
end

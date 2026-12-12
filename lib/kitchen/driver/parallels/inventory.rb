# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsExport
      class Inventory
        def initialize(run:, list_vms:, parse:)
          @run = run
          @list_vms = list_vms
          @parse = parse
        end

        def stopped(uuid)
          details = details(uuid)
          unless details["State"] == "stopped"
            raise ActionFailed, "Parallels VM #{uuid} must be stopped to package it"
          end

          details
        end

        def details(uuid)
          entries = @parse.call(@run.call("list", uuid, "--info", "--json"), "prlctl list --info")
          if entries.is_a?(Array) && entries.one? && entries.first.is_a?(Hash)
            details = entries.first
            home = details["Home"]
            unless %w{running stopped suspended paused}.include?(details["State"])
              raise ActionFailed, "Cannot establish Parallels VM power state"
            end
            return details if details["ID"] == uuid && home.is_a?(String) && home.start_with?("/") && !home.include?("\0")
          end

          raise ActionFailed, "Invalid Parallels VM details for #{uuid}"
        end

        def list
          entries = @list_vms.call
          unless entries.is_a?(Array) && entries.all? { |entry| valid_package_vm_entry?(entry) } &&
              entries.map { |entry| entry["uuid"].downcase }.uniq.size == entries.size
            raise ActionFailed, "Invalid Parallels VM inventory"
          end

          entries
        end

        def valid_package_vm_entry?(entry)
          entry.is_a?(Hash) && entry["uuid"].is_a?(String) &&
            entry["uuid"].match?(/\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/i) &&
            entry["name"].is_a?(String) && !entry["name"].empty?
        end
      end
    end
  end
end

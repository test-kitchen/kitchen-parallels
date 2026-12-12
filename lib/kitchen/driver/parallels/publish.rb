# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require_relative "cinc_boxes"
require_relative "publication"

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
          persisted = export_source.verify_package_source(state)
          export_source.restore_publish_source(state, shutdown_confirmed: false) if persisted[:parallels_publish_restart]
          unless persisted[:last_action] == "verify" && persisted[:last_error].nil? &&
              persisted.values_at(:instance_session_id, :last_action_id) == state.values_at(:instance_session_id, :last_action_id)
            raise ActionFailed, "Run kitchen verify successfully before publishing this Parallels instance"
          end

          export_clone.recover_publish_clone(state, persisted[:parallels_publish_clone]) if persisted[:parallels_publish_clone]
          publication = Publication.new(instance_directory(state), state, registry,
            instance_state_file, method(:checkpoint))
          release = publication.publish(progress: method(:info)) do |archive|
            export_package(state, archive, publishing: true)
          end
          info("Published #{config[:publish_box]} #{config[:publish_version]} (parallels/arm64) to #{release}")
          release
        end
      end
    end
  end
end

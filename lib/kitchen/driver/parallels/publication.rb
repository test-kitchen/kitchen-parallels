# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    class Publication
      def initialize(directory, state, registry, file, checkpoint)
        action = state[:last_action_id]
        unless Parallels::UUID.match?(action.to_s)
          raise ActionFailed, "Run kitchen verify again to record the revision for Parallels publication"
        end

        @file = file
        @checkpoint = checkpoint
        @registry = registry
        @identity = state.slice(:parallels_uuid, :instance_session_id, :last_action_id).merge(destination: registry.coordinates)
        @directory = directory
        @prefix = "publish-#{registry.release_key}-"
        @archive = File.join(directory, "#{@prefix}#{action}.box")
      end

      def publish(progress:)
        records = @file.read.fetch(:parallels_publications, [])
        pending = records.find { |entry| entry[:destination] == @registry.coordinates }
        files = Dir.glob("#{@prefix}*.box", base: @directory)
        if files.any? { |name| name != File.basename(@archive) } || (pending && pending.slice(*@identity.keys) != @identity)
          raise ActionFailed, "This release has a pending archive from a different verification. Set a new publish version."
        end

        if pending && pending[:released] && files.empty?
          release = @registry.verify_release(pending.fetch(:sha256), pending.fetch(:bytes))
          save(records - [pending])
          return release
        end

        if pending
          raise ActionFailed, "Retained archive changed" unless pending.except(:released) == fingerprint
        elsif !files.empty?
          raise ActionFailed, "Unrecorded publication archive. Choose a new version."
        end

        status = @registry.prepare(resume: !!pending)
        unless pending
          yield @archive
          pending = fingerprint
          records << pending
          save(records)
        end
        release = @registry.publish(@archive, active: status == "active", checksum: pending.fetch(:sha256), &progress)
        pending[:released] = true
        save(records)
        File.unlink(@archive)
        save(records - [pending])
        release
      rescue SystemCallError => e
        raise ActionFailed, "Cannot access publication archive: #{e.message}"
      end

      private

      def fingerprint
        unless File.lstat(@archive).file? && File.size?(@archive)
          raise ActionFailed, "Invalid retained Parallels archive"
        end

        @identity.merge(bytes: File.size(@archive), sha256: Digest::SHA256.file(@archive).hexdigest)
      end

      def save(records)
        saved = @file.read
        saved[:parallels_publications] = records
        @checkpoint.call(saved)
      end
    end
  end
end

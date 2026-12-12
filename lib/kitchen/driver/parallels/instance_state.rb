# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsExport
      class InstanceState
        def initialize(instance:, file:)
          @instance = instance
          @file = file
        end

        def read
          @file.read
        end

        def with_instance_lifecycle
          directory = File.dirname(@instance.state_path)
          FileUtils.mkdir_p(directory)
          lock_path = File.join(File.realpath(directory), "#{File.basename(@instance.state_path)}.parallels.lock")
          held_locks = Thread.current.thread_variable_get(:kitchen_parallels_locks) || []
          if held_locks.include?(lock_path)
            raise ActionFailed, "Cannot run a nested Parallels lifecycle transition for #{@instance.name}"
          end

          Thread.current.thread_variable_set(:kitchen_parallels_locks, held_locks)
          held_locks.push(lock_path)
          begin
            with_lifecycle_lock(lock_path) { yield }
          ensure
            held_locks.delete(lock_path)
          end
        end

        def with_lifecycle_lock(lock_path)
          # Waiters must keep using the same inode after destroy removes state.
          File.open(lock_path, File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lock|
            raise ActionFailed, "Cannot lock Parallels instance #{@instance.name}" unless lock.flock(File::LOCK_EX)

            yield
          end
        rescue Errno::ELOOP => e
          raise ActionFailed, "Cannot lock Parallels instance #{@instance.name}: #{e.message}"
        end

        def checkpoint(state)
          file = @file
          return file.write_atomically(state) if file.respond_to?(:write_atomically)

          directory = File.dirname(file.path)
          FileUtils.mkdir_p(directory)
          Dir.mktmpdir("parallels-state-", directory) do |root|
            pending = StateFile.new(root, @instance.name)
            pending.write(state)
            File.chmod(0o600, pending.path)
            File.open(pending.path, "rb") { |io| io.fsync }
            File.rename(pending.path, file.path)
          end
        end
      end
    end
  end
end

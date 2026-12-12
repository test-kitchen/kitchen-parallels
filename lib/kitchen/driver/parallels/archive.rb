# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsExport
      class Archive
        def initialize(runner:, verify:)
          @runner = runner
          @verify = verify
        end

        def publish_shared_package(output, bundle)
          staged = File.join(File.dirname(bundle), "package.box")
          package = Box::Package.new(staged, provider: "parallels", architecture: "arm64")
          package.publish(runner: @runner, before_publish: @verify) do |payload|
            name = File.basename(bundle)
            File.rename(bundle, File.join(payload, name))
            [name]
          end
          link_archive(staged, output)
        end

        def publish_legacy_package(output, bundle, stage)
          File.write(File.join(stage, "metadata.json"), JSON.generate(provider: "parallels"))
          archive = File.join(stage, "package.box")
          @runner.call("/usr/bin/tar", "-cf", archive, "-C", stage, "metadata.json", File.basename(bundle))
          File.chmod(0o600, archive)
          link_archive(archive, output)
        end

        def self.recover_copy(stage, root)
          receipt = File.join(stage, "copy.json")
          return unless File.file?(receipt) && !File.symlink?(receipt)

          copy = File.join(root, ".#{File.basename(stage)}.partial")
          return unless File.exist?(copy) || File.symlink?(copy)

          stat = File.lstat(copy)
          unless stat.file? && [stat.dev, stat.ino] == JSON.parse(File.read(receipt))
            raise ActionFailed, "Cannot verify ownership of interrupted archive copy"
          end

          File.unlink(copy)
        end

        private

        def link_archive(archive, output)
          @verify.call
          File.link(archive, output)
        rescue Errno::EXDEV
          stage = File.dirname(archive)
          root = File.dirname(output)
          path = File.join(root, ".#{File.basename(stage)}.partial")
          File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |copy|
            File.write(File.join(stage, "copy.json"), JSON.generate([copy.stat.dev, copy.stat.ino]))
            IO.copy_stream(archive, copy)
            copy.flush
            @verify.call
            File.link(path, output)
          end
        end
      end
    end
  end
end

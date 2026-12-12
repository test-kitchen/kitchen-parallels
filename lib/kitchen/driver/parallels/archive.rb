# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "tempfile" unless defined?(Tempfile)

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

        private

        def link_archive(archive, output)
          @verify.call
          File.link(archive, output)
        rescue Errno::EXDEV
          Tempfile.create(".parallels-box-", File.dirname(output)) do |copy|
            IO.copy_stream(archive, copy)
            copy.flush
            @verify.call
            File.link(copy.path, output)
          end
        end
      end
    end
  end
end

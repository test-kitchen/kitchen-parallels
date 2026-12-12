# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    class CincBoxes
      # Net::HTTP reads the body stream incrementally rather than buffering the box.
      class UploadBody
        MIB = 1024 * 1024

        def self.size_label(bytes)
          bytes < MIB ? "#{bytes} bytes" : "#{bytes / MIB} MiB"
        end

        def initialize(file, &progress)
          @file = file
          @progress = progress
          @size = file.size
          @interval = [@size / 4, 64 * MIB].max
          @next_report = @interval
          @read_bytes = 0
        end

        def read(*arguments)
          data = @file.read(*arguments)
          return unless data

          @read_bytes += data.bytesize
          if @read_bytes >= @next_report && @read_bytes < @size
            @progress.call("Streamed #{self.class.size_label(@read_bytes)} of #{self.class.size_label(@size)}")
            @next_report = (@read_bytes / @interval + 1) * @interval
          end
          data
        end
      end
      private_constant :UploadBody
    end
  end
end

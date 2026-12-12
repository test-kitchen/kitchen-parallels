# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

module Kitchen
  module Driver
    module ParallelsAccess
      private

      def winrm_loopback_host(volumes)
        host = instance.transport[:hostname] || "127.0.0.1"
        unless ["127.0.0.1", "::1"].include?(host)
          raise ActionFailed, "Parallels WinRM requires transport.hostname to be a loopback address (127.0.0.1 or ::1)"
        end
        unless volumes[:folders].empty?
          raise ActionFailed, "Parallels synced folders are unavailable with WinRM"
        end

        host
      end

      def wait_for_winrm(state)
        uuid = state.fetch(:parallels_uuid)
        # Create a fresh marker directly in this clone through Parallels Tools.
        marker = %{Join-Path $env:ProgramData "kitchen-winrm-#{SecureRandom.uuid}"}
        windows_guest_command(uuid, "New-Item -ItemType File -Path (#{marker}) -ErrorAction Stop | Out-Null")
        begin
          connection = instance.transport.connection(state)
          connection.wait_until_ready
          connection.execute("if (-not (Test-Path -LiteralPath (#{marker}) -PathType Leaf)) { exit 42 }")
        rescue Transport::WinrmFailed => e
          raise unless e.exit_code == 42

          raise ActionFailed, "The WinRM tunnel did not reach Parallels clone #{uuid}. Reconnect it to this clone and retry kitchen create."
        ensure
          remove_winrm_marker(uuid, marker)
        end
      end

      def remove_winrm_marker(uuid, marker)
        windows_guest_command(uuid, "Remove-Item -LiteralPath (#{marker}) -ErrorAction Stop")
      rescue ActionFailed => e
        debug("Could not remove the WinRM readiness marker from Parallels clone #{uuid}: #{e.message}")
      end

      def windows_guest_command(uuid, script)
        encoded = [script.encode("UTF-16LE")].pack("m0")
        execute_guest_command(uuid, "powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", encoded)
      end

      def configure_ssh(state)
        transport = instance.transport
        if !config[:insert_key] || transport[:ssh_key] || transport[:password]
          state.delete(:ssh_key) if state.delete(:parallels_generated_key)
          state.delete(:username) if state.delete(:parallels_generated_user)
          return
        end

        user = transport[:username]
        user = "vagrant" if user == "root" || user.nil?
        track_key = !state[:parallels_key_injected] || state.key?(:parallels_injected_keys)
        path = Box::SshBootstrap.install(instance_directory(state), runner: method(:command)) do |arguments|
          if track_key
            record = export_keys.record_injected_key(state, user, arguments)
            # Bind installation to the home directory recorded for later export.
            checked_install = 'test "$(cd -P "$HOME" && pwd -P)" = "$1" || exit 1' + "\nshift\n" + arguments.fetch(1)
            arguments = ["-c", checked_install, arguments.fetch(2), record.fetch(:home), *arguments.drop(3)]
          end
          guest_command(state.fetch(:parallels_uuid), "runuser", "-u", user, "--", "/bin/sh", *arguments, retry_invalid_job: true)
        end
        state[:ssh_key] = path
        state[:username] = user
        state[:parallels_generated_key] = true
        state[:parallels_generated_user] = true
      end

      def guest_command(uuid, *arguments, retry_invalid_job: false)
        execute_guest_command(uuid, Shellwords.join(arguments), retry_invalid_job: retry_invalid_job)
      end

      def execute_guest_command(uuid, *arguments, retry_invalid_job: false)
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30
        with_guest_session_retry(deadline, retry_invalid_job: retry_invalid_job) { prlctl("exec", uuid, *arguments) }
      end

      def with_guest_session_retry(deadline, retry_delay: -> { 2 }, retry_invalid_job: false)
        yield
      rescue ActionFailed => e
        unavailable = e.message.include?("Unable to open new session in this virtual machine")
        invalid_job = retry_invalid_job && e.message.lines.any? do |line|
          line.strip.match?(/\ASTDERR: PrlJob_(?:GetRetCode|GetResult|Wait): Invalid argument\. An invalid argument was passed\.\z/)
        end
        raise unless (unavailable || invalid_job) && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline

        sleep(retry_delay.call)
        retry
      end
    end
  end
end

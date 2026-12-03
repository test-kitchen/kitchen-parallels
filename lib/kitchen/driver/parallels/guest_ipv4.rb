# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "ipaddr" unless defined?(IPAddr)

module Kitchen
  module Driver
    module ParallelsGuestIPv4
      DHCP_LEASES = "/Library/Preferences/Parallels/parallels_dhcp_leases".freeze

      private

      def discover_guest_ipv4(uuid, network:)
        static_address = network[:static_ip]&.split("/")&.first
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        deadline = start + config[:ip_timeout]
        lease_fallback_at = start + [10, config[:ip_timeout] / 2.0].min
        if static_address
          cidr = network.fetch(:static_ip)
          host = static_host_adapter(network, cidr, deadline)
          configure_static_guest(uuid, cidr, deadline, host)
        end
        loop do
          vms = static_address ? vm_list(timeout: static_readiness_remaining(deadline)) : vm_list
          vm = vms.find { |entry| entry.fetch("uuid") == uuid }
          raise ActionFailed, "Parallels VM #{uuid} disappeared during boot" unless vm

          now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          static_readiness_remaining(deadline) if static_address
          # Static setup has already verified the address inside this VM.
          address = if static_address
                      static_address if vm["status"] == "running"
                    else
                      reported_ips(vm).find { |value| usable_ipv4?(value) }
                    end
          if !static_address && network[:mode] != "bridged" && now >= lease_fallback_at
            address ||= leased_ipv4(vm)
          end
          if address
            peers = vms.select { |entry| entry != vm && entry["status"] == "running" }
            if peers.any? { |entry| reported_ips(entry).include?(address) } ||
                (static_address && static_peer_uses_address?(peers, address))
              raise ActionFailed, "Multiple running Parallels VMs use #{address}. Assign unique static addresses or DHCP identities."
            end

            return address
          end

          remaining = deadline - now
          raise ActionFailed, "No guest IPv4 address for #{uuid}. Check guest networking and Parallels Tools." if remaining <= 0

          sleep([2, remaining].min)
        end
      end

      def reported_ips(vm)
        vm["ip_configured"].to_s.split(/[\s,]+/)
      end

      def static_peer_uses_address?(peers, address)
        peers.any? do |peer|
          name = peer.fetch("name")[%r{\Akitchen-([^/\\]+)-\h{8}(?:-\h{4}){3}-\h{12}\z}, 1]
          next false unless name

          state = StateFile.new(config[:kitchen_root], name).read
          peer["uuid"] == state[:parallels_uuid] && peer["name"] == state[:parallels_name] &&
            state.dig(:parallels_network, :static_ip)&.split("/")&.first == address
        rescue Errno::ENOENT
          false
        rescue StateFileLoadError => e
          raise ActionFailed, "Cannot check the static IPv4 of Parallels instance #{name}: #{e.message}"
        end
      end

      def usable_ipv4?(value)
        address = IPAddr.new(value)
        address.ipv4? && address.to_i > 0 && !address.loopback? && !address.link_local?
      rescue IPAddr::InvalidAddressError
        false
      end

      def static_host_adapter(network, cidr, deadline)
        case network[:mode]
        when "host-only" then name = network.fetch(:host_only_network, "Host-Only")
        when "shared" then name = "Shared"
        else return
        end

        host_network = read_json(
          command("prlsrvctl", "net", "info", name, "--json", timeout: [2, static_readiness_remaining(deadline)].min),
          "prlsrvctl net info"
        )
        return unless host_network.is_a?(Hash) && host_network["Type"] == network[:mode]

        adapter = host_network["Parallels adapter"]
        host = adapter["IPv4 address"] if adapter.is_a?(Hash)
        host if host.is_a?(String) && usable_ipv4?(host) &&
          host != cidr.split("/").first && IPAddr.new(cidr).include?(host)
      rescue ActionFailed
        # An unavailable host-side adapter does not prevent static guest setup.
        nil
      end

      def configure_static_guest(uuid, cidr, deadline, host)
        script = <<~'SH'
          cidr=$1
          host=$2
          # Explicit networking supports images with a single Ethernet adapter.
          nic=
          for device in /sys/class/net/*/device; do
            path=${device%/device}
            [ -d "$device" ] && [ "$(cat "$path/type")" = 1 ] || continue
            [ -z "$nic" ] || { echo "Static IPv4 requires one Ethernet adapter" >&2; exit 1; }
            nic=${path##*/}
          done
          [ -n "$nic" ] || { echo "No Ethernet adapter for static IPv4" >&2; exit 1; }

          trap 'echo "Guest adapter $nic did not acquire static IPv4 $cidr without DHCP" >&2; exit 1' TERM
          discover_netplan=
          if command -v netplan >/dev/null && command -v networkctl >/dev/null; then
            discover_netplan=yes
          fi
          while :; do
            # The definition ID can differ from the NIC name, and networkd may still be starting.
            if [ -n "$discover_netplan" ] && status=$(LC_ALL=C networkctl status --no-pager "$nic" 2>/dev/null); then
              definition=$(echo "$status" |
                sed -n 's|^ *Network File: /run/systemd/network/10-netplan-\(.*\)\.network$|\1|p')
              if [ -n "$definition" ]; then
                netplan set --origin-hint 99-kitchen-static "ethernets.$definition={dhcp4: false, addresses: [$cidr]}"
                netplan apply
                discover_netplan=
              fi
            fi

            # Parallels can report its configured IP before the guest owns it.
            if addresses=$(ip -4 -o addr show dev "$nic" scope global) && echo "$addresses" | awk -v cidr="$cidr" '
              $4 == cidr { found = 1 }
              /[[:space:]]dynamic[[:space:]]/ { dynamic = 1 }
              END { exit !(found && !dynamic) }
            '; then
              # Prime neighbour discovery without delaying the confirmed address result.
              if [ -n "$host" ] && command -v ping >/dev/null; then
                ping -I "$nic" -c 1 -w 1 "$host" </dev/null >/dev/null 2>&1 &
              fi
              exit 0
            fi
            sleep 1
          done
        SH
        retry_delay = -> { [2, static_readiness_remaining(deadline)].min }
        # Parallels can return an invalid job result while the guest session starts.
        # Reapplying this static address is safe if the previous call took effect.
        with_guest_session_retry(deadline, retry_delay: retry_delay, retry_invalid_job: true) do
          remaining = static_readiness_remaining(deadline)
          arguments = ["timeout", format("%.9fs", remaining), "/bin/sh", "-eu", "-c", script, "kitchen-static-ip", cidr, host.to_s]
          prlctl("exec", uuid, Shellwords.join(arguments), timeout: remaining)
        end
      end

      def static_readiness_remaining(deadline)
        remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise ActionFailed, "Timed out waiting for static guest IPv4 readiness" if remaining <= 0

        remaining
      end

      def leased_ipv4(vm)
        macs = vm.fetch("mac", "").downcase.delete(":-").split
        return if macs.empty? || vm["status"] != "running"

        File.foreach(DHCP_LEASES).filter_map do |line|
          lease = /\A\s*([\d.]+)="(\d+),(\d+),([0-9a-f]+),[^"]*"/i.match(line)
          next unless lease

          address, expiry, duration, mac = lease.captures
          next unless macs.include?(mac.downcase) && expiry.to_i > Time.now.to_i && usable_ipv4?(address)

          [expiry.to_i - duration.to_i, address]
        end.max&.last
      rescue Errno::EACCES, Errno::ENOENT, Errno::EPERM
        nil
      end
    end
  end
end

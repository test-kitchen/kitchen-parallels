# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "etc" unless defined?(Etc)

require "socket" unless defined?(Socket)

module Kitchen
  module Driver
    module ParallelsNetwork
      class ForwardPortInUse < ActionFailed; end
      private_constant :ForwardPortInUse

      private

      def network_configuration
        mode, static_ip, forward, bridge = config.values_at(:network_mode, :static_ip, :port_forward, :bridge_interface)
        mode = "shared" if mode.nil? && !forward.nil?
        if !mode.nil? && !%w{shared host-only bridged}.include?(mode)
          raise ActionFailed, "driver.network_mode must be shared, host-only or bridged"
        end
        if mode == "bridged" && config[:insert_key]
          raise ActionFailed, "Bridged networking requires a guest with preconfigured SSH credentials"
        end
        if !static_ip.nil? && (!mode || !static_ip.is_a?(String) ||
            !static_ip.match?(%r{\A[0-9.]+/(?:[1-9]|[12][0-9]|3[0-2])\z}) ||
            !usable_ipv4?(static_ip.split("/").first))
          raise ActionFailed, "driver.static_ip requires an explicit network mode and an IPv4 address with a CIDR prefix"
        end

        unless forward.nil?
          raise ActionFailed, "driver.port_forward requires shared networking" unless mode == "shared"

          forward = normalize_port_forward(forward)
        end

        private_network = config[:host_only_network]
        validate_bridge_interface(mode, bridge) unless bridge.nil?
        validate_host_only_network(mode, private_network) unless private_network.nil?
        { mode: mode, static_ip: static_ip, forward: forward, bridge_interface: bridge, host_only_network: private_network }.compact
      end

      def normalize_port_forward(forward)
        unless forward.is_a?(Hash) && (forward.keys - %i{host_port guest_port protocol fallback_ports}).empty? &&
            forward.values_at(:host_port, :guest_port).all? { |port| valid_forward_port?(port) }
          raise ActionFailed, "driver.port_forward requires integer host_port and guest_port values from 1 to 65535"
        end

        protocol = forward.fetch(:protocol, "tcp")
        unless %w{tcp udp}.include?(protocol)
          raise ActionFailed, "driver.port_forward protocol must be tcp or udp"
        end

        if forward.key?(:fallback_ports)
          range = forward[:fallback_ports]
          unless range.is_a?(Array) && range.size == 2 &&
              range.all? { |port| valid_forward_port?(port) } && range.first <= range.last
            raise ActionFailed, "driver.port_forward fallback_ports must be two ascending ports from 1 to 65535"
          end
        end

        # Explicit TCP and records saved before protocol selection have the same identity.
        protocol == "tcp" ? forward.reject { |key, _| key == :protocol } : forward
      end

      def valid_forward_port?(port)
        port.is_a?(Integer) && (1..65535).cover?(port)
      end

      def validate_bridge_interface(mode, bridge)
        unless mode == "bridged" && bridge.is_a?(String) && bridge.match?(/\A[a-zA-Z][a-zA-Z0-9]*[0-9]\z/)
          raise ActionFailed, "driver.bridge_interface requires bridged networking and a host interface name such as en0"
        end

        return if network_inventory.any? { |entry| entry["Type"] == "bridged" && entry["Bound To"] == bridge }

        raise ActionFailed, "Parallels does not list #{bridge} as a bridged host interface"
      end

      def validate_host_only_network(mode, name)
        unless mode == "host-only" && name.is_a?(String) && !name.strip.empty? && !name.start_with?("-")
          raise ActionFailed, "driver.host_only_network requires host-only networking and a network name"
        end

        return if network_inventory.any? { |entry| entry["Type"] == "host-only" && entry["Network ID"] == name }

        raise ActionFailed, "Parallels does not list #{name} as a host-only network"
      end

      def configure_network(uuid, network)
        return unless network[:mode]

        arguments = ["--type", network.fetch(:mode)]
        interface = network[:bridge_interface] || network[:host_only_network]
        arguments.push("--iface", interface) if interface
        prlctl("set", uuid, "--device-set", "net0", *arguments)
        return unless network[:static_ip]

        prlctl("set", uuid, "--device-set", "net0", "--configure", "yes", "--dhcp", "no")
        prlctl("set", uuid, "--device-set", "net0", "--ipadd", network.fetch(:static_ip))
      end

      def install_port_forward(state)
        name, expected, protocol = port_forward_rule(state)
        with_shared_forward_rules(protocol) do |rules|
          raise ActionFailed, "Parallels Shared network is unavailable" unless rules

          if rules[name] == expected
            report_fallback_port(state, protocol)
            return
          end
          if rules.key?(name)
            raise ActionFailed, "The Parallels #{protocol.upcase} forward name is already in use"
          end

          requested_port = expected.fetch("source port")
          fallback_ports = state.dig(:parallels_network, :forward, :fallback_ports) unless state[:parallels_forward_attempted]
          host_port = select_forward_port(requested_port, protocol, rules, fallback_ports)
          state[:parallels_forward_host_port] = host_port if host_port != requested_port
          state[:parallels_forward_attempted] = true
          checkpoint(state)
          arguments = [name, host_port, expected.fetch("destination IP/VM id"), expected.fetch("destination port")]
          command("prlsrvctl", "net", "set", "Shared", "--nat-#{protocol}-add", arguments.join(","))
          report_fallback_port(state, protocol)
        end
      end

      def select_forward_port(requested_port, protocol, rules, fallback_ports)
        used_ports = rules.values.map { |rule| rule["source port"] }
        if used_ports.include?(requested_port)
          raise ForwardPortInUse, "The Parallels #{protocol.upcase} forward name or host port is already in use"
        end

        ensure_forward_port_available(requested_port, protocol)
        requested_port
      rescue ForwardPortInUse
        raise unless fallback_ports

        first, last = fallback_ports
        selected = (first..last).find do |port|
          next false if port == requested_port || used_ports.include?(port)

          begin
            ensure_forward_port_available(port, protocol)
            true
          rescue ForwardPortInUse
            false
          end
        end
        return selected if selected

        raise ActionFailed, "No available Parallels Shared #{protocol.upcase} host port in fallback range #{first}-#{last}"
      end

      def report_fallback_port(state, protocol)
        port = state[:parallels_forward_host_port]
        info("Parallels Shared #{protocol.upcase} forward selected fallback host port #{port}") if port
      end

      def ensure_forward_port_available(port, protocol)
        socket_type = protocol == "udp" ? Socket::SOCK_DGRAM : Socket::SOCK_STREAM
        Socket.open(Socket::AF_INET, socket_type) do |socket|
          socket.bind(Socket.sockaddr_in(port, "0.0.0.0"))
        end
      rescue Errno::EADDRINUSE
        raise ForwardPortInUse, "The Parallels Shared #{protocol.upcase} host port #{port} is already in use by a local socket"
      end

      def remove_port_forward(state)
        return unless state[:parallels_forward_attempted]

        name, expected, protocol = port_forward_rule(state)
        with_shared_forward_rules(protocol) do |rules|
          if rules && rules[name] == expected
            command("prlsrvctl", "net", "set", "Shared", "--nat-#{protocol}-del", name)
          end
          state.delete(:parallels_forward_attempted)
          state.delete(:parallels_forward_host_port)
          checkpoint(state)
        end
      end

      def with_shared_forward_rules(protocol)
        # Shared NAT is host-wide. Serialise Kitchen updates across this user's projects.
        path = File.join(Etc.getpwuid(Process.uid).dir, ".kitchen-parallels-nat.lock")
        acquired = false
        File.open(path, File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lock|
          raise ActionFailed, "Cannot lock the Parallels Shared network" unless lock.flock(File::LOCK_EX)

          acquired = true
          yield shared_forward_rules(protocol)
        end
      rescue SystemCallError => e
        raise if acquired

        raise ActionFailed, "Cannot lock the Parallels Shared network: #{e.message}"
      end

      def port_forward_rule(state)
        forward = state.fetch(:parallels_network).fetch(:forward)
        ["kitchen-#{state.fetch(:parallels_token)}", {
          "source port" => state.fetch(:parallels_forward_host_port) { forward.fetch(:host_port) },
          "destination IP/VM id" => "{#{state.fetch(:parallels_uuid)}}",
          "destination port" => forward.fetch(:guest_port),
        }, forward.fetch(:protocol, "tcp")]
      end

      def network_inventory
        networks = read_json(command("prlsrvctl", "net", "list", "--json"), "prlsrvctl net list")
        valid = networks.is_a?(Array) && networks.all? do |network|
          network.is_a?(Hash) && network["Network ID"].is_a?(String) && network["Type"].is_a?(String)
        end
        unless valid
          raise ActionFailed, "Invalid network inventory from prlsrvctl net list"
        end

        networks
      end

      def shared_forward_rules(protocol)
        shared = network_inventory.find { |network| network["Network ID"] == "Shared" && network["Type"] == "shared" }
        return unless shared

        nat = shared.fetch("NAT server", {})
        rules = nat.fetch("#{protocol.upcase} rules", {}) if nat.is_a?(Hash)
        unless rules.is_a?(Hash) && rules.values.all?(Hash)
          raise ActionFailed, "Invalid Shared #{protocol.upcase} rules from prlsrvctl net list"
        end

        rules
      end
    end
  end
end

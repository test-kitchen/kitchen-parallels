# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "minitest/autorun"
require "minitest/mock"
require "open3"
require "kitchen/driver/parallels"

describe Kitchen::Driver::Parallels do
  it "rejects forwarding on a host-only network before touching Parallels" do
    driver = Kitchen::Driver::Parallels.new(box: "fixture.box", network_mode: "host-only",
      port_forward: { host_port: 22022, guest_port: 22 })
    state = {}

    error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
    assert_match(/requires.*shared/, error.message)
    assert_empty state
  end

  it "rejects an unavailable bridge before saving instance state" do
    driver = Kitchen::Driver::Parallels.new(box: "fixture.box", network_mode: "bridged",
      bridge_interface: "en9", insert_key: false)
    inventory = Minitest::Mock.new
    inventory.expect(:call, '[{"Network ID":"Wi-Fi (en0)","Type":"bridged","Bound To":"en0"}]', ["prlsrvctl", "net", "list", "--json"])
    state = {}

    driver.stub(:command, inventory) do
      error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
      assert_match(/does not list en9/, error.message)
    end

    assert_empty state
    inventory.verify
  end

  it "rejects a malformed provider network inventory before saving bridge state" do
    driver = Kitchen::Driver::Parallels.new(box: "fixture.box", network_mode: "bridged",
      bridge_interface: "en0", insert_key: false)
    inventory = Minitest::Mock.new
    inventory.expect(:call, "[null]", ["prlsrvctl", "net", "list", "--json"])
    state = {}

    driver.stub(:command, inventory) do
      error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
      assert_match(/Invalid network inventory/, error.message)
    end

    assert_empty state
    inventory.verify
  end

  it "sets an explicit bridged host interface on the first adapter" do
    driver = Kitchen::Driver::Parallels.new
    provider = Minitest::Mock.new
    provider.expect(:call, "", ["set", "vm", "--device-set", "net0", "--type", "bridged", "--iface", "en0"])

    driver.stub(:prlctl, provider) do
      driver.send(:configure_network, "vm", { mode: "bridged", bridge_interface: "en0" })
    end

    provider.verify
  end

  it "rejects a name that does not identify an existing host-only network before provisioning" do
    driver = Kitchen::Driver::Parallels.new(box: "fixture.box", network_mode: "host-only",
      host_only_network: "Private lab")
    inventory = Minitest::Mock.new
    inventory.expect(:call, '[{"Network ID":"Private lab","Type":"bridged"}]', ["prlsrvctl", "net", "list", "--json"])
    state = {}

    driver.stub(:command, inventory) do
      error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
      assert_match(/does not list Private lab as a host-only network/, error.message)
    end

    assert_empty state
    inventory.verify
  end

  it "preserves a named private network in the config and selects it on the first adapter" do
    driver = Kitchen::Driver::Parallels.new(network_mode: "host-only", host_only_network: "Private lab")
    inventory = Minitest::Mock.new
    inventory.expect(:call, '[{"Network ID":"Private lab","Type":"host-only"}]', ["prlsrvctl", "net", "list", "--json"])
    provider = Minitest::Mock.new
    provider.expect(:call, "", ["set", "vm", "--device-set", "net0", "--type", "host-only", "--iface", "Private lab"])

    driver.stub(:command, inventory) do
      driver.stub(:prlctl, provider) do
        network = driver.send(:network_configuration)
        assert_equal({ mode: "host-only", host_only_network: "Private lab" }, network)
        driver.send(:configure_network, "vm", network)
      end
    end

    inventory.verify
    provider.verify
  end

  it "only probes an on-subnet host adapter on the selected virtual network" do
    driver = Kitchen::Driver::Parallels.new
    network = { mode: "host-only", host_only_network: "Private lab" }
    cidr = "10.37.129.10/24"
    inventory = { "Type" => "host-only", "Parallels adapter" => { "IPv4 address" => "10.37.129.2" } }
    command = lambda do |*arguments, timeout:|
      assert_equal ["prlsrvctl", "net", "info", "Private lab", "--json"], arguments
      assert_equal 2, timeout
      JSON.generate(inventory)
    end

    Process.stub(:clock_gettime, 100) do
      driver.stub(:command, command) do
        assert_equal "10.37.129.2", driver.send(:static_host_adapter, network, cidr, 110)
        assert_nil driver.send(:static_host_adapter, network, "192.0.2.10/24", 110)
        assert_nil driver.send(:static_host_adapter, { mode: "bridged" }, cidr, 110)
      end
    end
  end

  it "shares the IPv4 deadline between guest setup and polling and applies Netplan once" do
    cidr = "10.37.129.10/24"
    with_network_driver({ mode: "host-only", static_ip: cidr }, network_mode: "host-only", static_ip: cidr, ip_timeout: 30) do |driver, state, vm|
      now = 100
      guest_timeouts = []
      inventory_timeouts = []
      command = lambda do |_program, operation, *args, timeout: nil|
        case operation
        when "exec"
          guest_timeouts << timeout
          assert_equal vm.fetch("uuid"), args.fetch(0)
          guest_time, *shell_command = Shellwords.split(args.fetch(1)).drop(1)
          assert_in_delta timeout, guest_time.delete_suffix("s").to_f
          if guest_timeouts.one?
            raise Kitchen::ActionFailed, "Unable to open new session in this virtual machine"
          end

          if guest_timeouts.size == 2
            raise Kitchen::ActionFailed, "STDERR: PrlJob_GetRetCode: Invalid argument. An invalid argument was passed."
          end

          if guest_timeouts.size == 3
            raise Kitchen::ActionFailed, "STDERR: PrlJob_Wait: Invalid argument. An invalid argument was passed."
          end

          if guest_timeouts.size == 4
            raise Kitchen::ActionFailed, "STDERR: PrlJob_GetResult: Invalid argument. An invalid argument was passed."
          end

          assert_static_profile_applied_once(shell_command)
          now += 19
        when "list"
          inventory_timeouts << timeout
          vm["ip_configured"] = "fe80::24"
          JSON.generate([vm])
        else
          flunk("Unexpected command: #{operation}")
        end
      end

      Process.stub(:clock_gettime, ->(_clock) { now }) do
        driver.stub(:sleep, ->(seconds) { now += seconds }) do
          driver.stub(:command, command) { driver.create(state) }
        end
      end

      assert_equal [30, 28, 26, 24, 22], guest_timeouts
      assert_equal [nil, 3], inventory_timeouts
      assert_equal "10.37.129.10", state[:hostname]
    end
  end

  it "rejects invalid static IPv4 settings before touching Parallels" do
    [nil, "host-only", "host-only", "host-only", "host-only"].zip(
      %w{10.37.129.10/24 10.37.129.10 10.37.129.10/33 127.0.0.1/24 999.37.129.10/24}
    ).each do |mode, cidr|
      driver = Kitchen::Driver::Parallels.new(box: "fixture.box", network_mode: mode, static_ip: cidr)
      state = {}

      error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
      assert_match(/static_ip requires/, error.message)
      assert_empty state
    end
  end

  it "rejects a peer's saved static address when provider inventory is stale" do
    cidr = "10.37.129.10/24"
    with_network_driver({ mode: "host-only", static_ip: cidr }, network_mode: "host-only", static_ip: cidr) do |driver, state, vm|
      peer_uuid = "11111111-1111-4111-8111-111111111111"
      peer_name = "kitchen-peer-#{peer_uuid}"
      Kitchen::StateFile.new(driver[:kitchen_root], "peer").write(
        parallels_uuid: peer_uuid, parallels_name: peer_name,
        parallels_network: { static_ip: "10.37.129.10/25" }
      )
      peer = { "uuid" => peer_uuid, "name" => peer_name, "status" => "running", "ip_configured" => "fe80::42" }
      vm["ip_configured"] = "fe80::24"
      command = lambda do |_, operation, *_, **_|
        case operation
        when "list" then JSON.generate([vm, peer])
        when "exec" then ""
        else flunk("Unexpected command: #{operation}")
        end
      end
      driver.stub(:command, command) do
        error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
        assert_includes error.message, "Multiple running Parallels VMs use 10.37.129.10"
      end
      refute state.key?(:hostname)
    end
  end

  it "waits for the requested host-only address rather than an earlier reported address" do
    with_network_driver({ mode: "host-only", static_ip: "10.37.129.10/24" }, network_mode: "host-only", static_ip: "10.37.129.10/24") do |driver, state, vm|
      vm["ip_configured"] = "10.37.129.9,10.37.129.10"
      vm["status"] = "stopped"
      settings = []
      guest_attempts = 0
      starts = 0
      command = lambda do |*args|
        case args[1]
        when "list" then JSON.generate([vm])
        when "set" then settings << args.drop(3)
        when "start"
          starts += 1
          vm["status"] = "running"
        when "exec"
          assert_equal "running", vm["status"]
          assert_equal state[:parallels_uuid], args[2]
          assert_equal ["10.37.129.10/24", "10.37.129.2"], Shellwords.split(args.fetch(3)).last(2)
          guest_attempts += 1
          raise Kitchen::ActionFailed, "Guest adapter still uses DHCP" if guest_attempts == 1
        else flunk("Unexpected command: #{args.inspect}")
        end
      end

      driver.stub(:command, command) do
        error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
        assert_match(/still uses DHCP/, error.message)
        refute state.key?(:hostname)
        driver.create(state)
      end
      assert_equal 1, starts
      assert_equal 2, guest_attempts
      assert_includes settings, %w{--device-set net0 --type host-only}
      assert_includes settings, %w{--device-set net0 --ipadd 10.37.129.10/24}
      assert_equal "10.37.129.10", state[:hostname]
    end
  end

  it "refuses an occupied TCP port before adding or recording a Shared rule" do
    TCPServer.open("127.0.0.1", 0) do |listener|
      port = listener.addr[1]
      forward = { host_port: port, guest_port: 22 }
      with_network_driver({ mode: "shared", forward: forward }, port_forward: forward) do |driver, state, _|
        driver.stub(:shared_forward_rules, {}) do
          driver.stub(:command, ->(*) { flunk "unexpected provider mutation" }) do
            error = assert_raises(Kitchen::ActionFailed) { driver.send(:install_port_forward, state) }
            assert_includes error.message, "Shared TCP host port #{port} is already in use"
          end
        end
        refute state.key?(:parallels_forward_attempted)
      end
    end
  end

  it "checks an occupied UDP port independently of TCP" do
    UDPSocket.open do |listener|
      port = nil
      10.times do
        TCPServer.open("127.0.0.1", 0) do |tcp|
          candidate = tcp.addr[1]
          listener.bind("127.0.0.1", candidate)
          port = candidate
        end
        break
      rescue Errno::EADDRINUSE
        next
      end
      assert port, "could not reserve a test port for both protocols"
      driver = Kitchen::Driver::Parallels.new

      driver.send(:ensure_forward_port_available, port, "tcp")
      error = assert_raises(Kitchen::ActionFailed) { driver.send(:ensure_forward_port_available, port, "udp") }
      assert_includes error.message, "Shared UDP host port #{port} is already in use"
    end
  end

  it "normalizes explicit TCP to the legacy saved rule configuration" do
    forward = { host_port: 22022, guest_port: 22 }
    driver = Kitchen::Driver::Parallels.new(port_forward: forward.merge(protocol: "tcp"))

    assert_equal({ mode: "shared", forward: forward }, driver.send(:network_configuration))
  end

  %w{tcp udp}.each do |protocol|
    it "recovers a #{protocol} forward after an uncertain add and preserves foreign rules during destroy" do
      forward = { host_port: 22022, guest_port: 22 }
      forward[:protocol] = protocol if protocol == "udp"
      with_network_driver({ mode: "shared", forward: forward }, port_forward: forward) do |driver, state, vm|
        token = state.fetch(:parallels_token)
        rule_name = "kitchen-#{token}"
        foreign = { "source port" => 22023, "destination IP/VM id" => "{foreign}", "destination port" => 22 }
        rules = { "foreign" => foreign }
        adds = 0
        command = lambda do |*args|
          case args
          when ["prlsrvctl", "net", "list", "--json"]
            JSON.generate([{ "Network ID" => "Shared", "Type" => "shared", "NAT server" => { "#{protocol.upcase} rules" => rules } }])
          when ["prlsrvctl", "net", "set", "Shared", "--nat-#{protocol}-add", "#{rule_name},22022,{#{token}},22"]
            adds += 1
            rules[rule_name] = { "source port" => 22022, "destination IP/VM id" => "{#{token}}", "destination port" => 22 }
            raise Kitchen::ActionFailed, "Connection lost after adding rule"
          when ["prlsrvctl", "net", "set", "Shared", "--nat-#{protocol}-del", rule_name]
            rules.delete(rule_name)
          else
            assert_equal "prlctl", args.first
            case args[1]
            when "list" then JSON.generate([vm])
            when "stop" then assert_equal [token, "--kill"], args.drop(2)
            when "delete" then assert_equal [token], args.drop(2)
            else flunk("Unexpected command: #{args.inspect}")
            end
          end
        end

        checks = 0
        ensure_available = ->(_, _) { checks += 1 }
        driver.stub(:ensure_forward_port_available, ensure_available) do
          driver.stub(:command, command) do
            assert_raises(Kitchen::ActionFailed) { driver.create(state) }
            driver.create(state)
            assert_equal 1, adds
            assert_equal 1, checks
            driver.destroy(state)
          end
        end
        assert_equal({ "foreign" => foreign }, rules)
      end
    end
  end

  it "reserves a fallback port across uncertain adds and cleans up only the selected rule" do
    forward = { host_port: 22022, guest_port: 22, fallback_ports: [22023, 22024] }
    with_network_driver({ mode: "shared", forward: forward }, port_forward: forward) do |driver, state, _|
      token = state.fetch(:parallels_token)
      rule_name = "kitchen-#{token}"
      foreign = { "source port" => 22022, "destination IP/VM id" => "{foreign}", "destination port" => 22 }
      other = foreign.merge("source port" => 22023)
      selected = foreign.merge("source port" => 22024, "destination IP/VM id" => "{#{token}}")
      inventory = { "foreign" => foreign, "other" => other }
      commands = []
      command = lambda do |*args|
        commands << args
        if args.include?("--nat-tcp-add")
          assert_equal 22024, state[:parallels_forward_host_port]
          assert state[:parallels_forward_attempted]
          inventory[rule_name] = selected
          raise Kitchen::ActionFailed, "Connection lost after adding rule"
        end

        inventory.delete(args.last)
      end
      checked = Minitest::Mock.new
      checked.expect(:call, nil, [22024, "tcp"])

      driver.stub(:shared_forward_rules, inventory) do
        driver.stub(:info, ->(_) {}) do
          driver.stub(:command, command) do
            driver.stub(:ensure_forward_port_available, checked) do
              error = assert_raises(Kitchen::ActionFailed) { driver.send(:install_port_forward, state) }
              assert_match(/Connection lost/, error.message)
              inventory.delete("foreign")
              driver.send(:install_port_forward, state)
              assert_equal 22024, state[:parallels_forward_host_port]
              driver.send(:remove_port_forward, state)
              refute state.key?(:parallels_forward_host_port)
            end
          end
        end
      end
      checked.verify
      assert_equal [
        ["prlsrvctl", "net", "set", "Shared", "--nat-tcp-add", "#{rule_name},22024,{#{token}},22"],
        ["prlsrvctl", "net", "set", "Shared", "--nat-tcp-del", rule_name],
      ], commands
      assert_equal({ "other" => other }, inventory)
    end
  end

  it "rejects an exhausted fallback range before recording an attempted add" do
    forward = { host_port: 22022, guest_port: 22, fallback_ports: [22023, 22023] }
    with_network_driver({ mode: "shared", forward: forward }, port_forward: forward) do |driver, state, _|
      inventory = { "requested" => { "source port" => 22022 }, "fallback" => { "source port" => 22023 } }
      driver.stub(:shared_forward_rules, inventory) do
        error = assert_raises(Kitchen::ActionFailed) { driver.send(:install_port_forward, state) }
        assert_match(/No available.*22023-22023/, error.message)
      end
      refute state.key?(:parallels_forward_attempted)
      refute state.key?(:parallels_forward_host_port)
    end
  end

  it "preserves system errors from forwarding after acquiring the Shared lock" do
    forward = { host_port: 22022, guest_port: 22 }
    with_network_driver({ mode: "shared", forward: forward }, port_forward: forward) do |driver, state, _|
      driver.stub(:shared_forward_rules, ->(_protocol) { raise Errno::EACCES, "NAT inventory" }) do
        error = assert_raises(Errno::EACCES) { driver.send(:install_port_forward, state) }
        assert_match(/NAT inventory/, error.message)
      end
    end
  end

  it "retains cleanup state on inventory failures and destroys after Shared is confirmed absent" do
    forward = { host_port: 22022, guest_port: 22 }
    with_network_driver({ mode: "shared", forward: forward }, port_forward: forward) do |driver, state, vm|
      token = state.fetch(:parallels_token)
      state[:parallels_forward_attempted] = true
      inventory = nil
      commands = []
      command = lambda do |*args|
        commands << args
        case args
        when %w{prlsrvctl net list --json}
          raise Kitchen::ActionFailed, "Inventory command failed" unless inventory

          inventory
        when ["prlctl", "stop", token, "--kill"], ["prlctl", "delete", token]
          nil
        else
          flunk("Unexpected command: #{args.inspect}") unless args.take(2) == %w{prlctl list}
          JSON.generate([vm])
        end
      end

      driver.stub(:command, command) do
        lock = Minitest::Mock.new
        lock.expect(:flock, false, [File::LOCK_EX])
        unavailable_lock = ->(*_args, &block) { block.call(lock) }
        File.stub(:open, unavailable_lock) do
          error = assert_raises(Kitchen::ActionFailed) { driver.destroy(state) }
          assert_match(/Cannot lock/, error.message)
        end
        lock.verify
        assert_empty commands
        assert state[:parallels_forward_attempted]

        [nil, "{", "[{}]", '[{"Network ID":"Shared","Type":"shared","NAT server":[]}]'].each do |output|
          inventory = output
          commands.clear
          assert_raises(Kitchen::ActionFailed) { driver.destroy(state) }
          assert state[:parallels_forward_attempted]
          assert_equal [%w{prlsrvctl net list --json}], commands
        end

        inventory = '[{"Network ID":"Host-Only","Type":"host-only"}]'
        error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
        assert_match(/Shared network is unavailable/, error.message)
        Dir.stub(:tmpdir, "/unused-tmpdir") { driver.destroy(state) }
        assert_includes commands, ["prlctl", "delete", token]
        refute state.key?(:parallels_forward_attempted)
        assert File.file?(File.join(Etc.getpwuid(Process.uid).dir, ".kitchen-parallels-nat.lock"))
      end
    end
  end

  it "falls back to the newest current DHCP lease for the running VM's exact MAC" do
    now = Time.utc(2026, 1, 1)
    timestamp = now.to_i
    # The expired and foreign leases started after both eligible leases.
    rows = [
      %Q{10.0.0.2="#{timestamp - 1},10,001c422a8e5f,last"},
      %Q{10.0.0.3="#{timestamp + 100},10,001c422a8e50,last"},
      %Q{10.0.0.4="#{timestamp + 20},70,001c422a8e5f,last"},
      %Q{10.0.0.5="#{timestamp + 50},150,001c422a8e5f,last"},
    ]
    with_network_driver({}, ip_timeout: 4) do |driver, state, vm|
      vm["ip_configured"] = "2001:db8::10 fe80::2"
      vm["mac"] = "00:1C:42:2A:8E:5F"
      elapsed = 0
      lease_reads = []
      read_leases = lambda do |_path|
        lease_reads << elapsed
        rows.each
      end

      command = ->(*) { JSON.generate([vm]) }
      Time.stub(:now, now) do
        Process.stub(:clock_gettime, ->(_clock) { elapsed }) do
          driver.stub(:sleep, ->(seconds) { elapsed += seconds }) do
            driver.stub(:command, command) do
              File.stub(:foreach, read_leases) do
                vm["status"] = "stopped"
                error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
                assert_match(/No guest IPv4 address/, error.message)
                refute state.key?(:hostname)
                assert_empty lease_reads

                vm["status"] = "running"
                elapsed = 0
                driver.create(state)
              end
            end
          end
        end
      end

      assert_equal [2], lease_reads
      assert_equal "10.0.0.4", state[:hostname]
    end
  end

  it "selects IPv4 on dual-stack guests and rejects IPv6-only guests without a lease" do
    with_network_driver({}, ip_timeout: 2) do |driver, state, vm|
      vm["ip_configured"] = "fe80::2, 2001:db8::10"
      elapsed = 0
      command = ->(*) { JSON.generate([vm]) }
      Process.stub(:clock_gettime, ->(_clock) { elapsed }) do
        driver.stub(:sleep, ->(seconds) { elapsed += seconds }) do
          driver.stub(:command, command) do
            error = assert_raises(Kitchen::ActionFailed) { driver.create(state) }
            assert_match(/No guest IPv4 address/, error.message)
            refute state.key?(:hostname)

            vm["ip_configured"] += " 10.37.129.10"
            driver.create(state)
          end
        end
      end

      assert_equal "10.37.129.10", state[:hostname]
    end
  end

  def assert_static_profile_applied_once(shell_command)
    shell, flags, command_flag, script, name, cidr, host = shell_command
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p("#{root}/eth0/device")
      File.write("#{root}/eth0/type", "1\n")
      commands = <<~'SH'
        elapsed=0
        sleep() {
          elapsed=$((elapsed + 1))
          [ "$elapsed" -lt 6 ]
        }
        networkctl() {
          [ "$elapsed" -gt 0 ] || return 1
          [ "$elapsed" -ge 2 ] || return 0
          echo '  Network File: /run/systemd/network/10-netplan-uplink.network'
        }
        netplan() { echo "$*"; }
        ip() {
          [ "$elapsed" -ge 4 ] || return 1
          echo '2: eth0 inet 10.37.129.10/24 scope global eth0'
        }
      SH
      ping = File.join(root, "ping")
      File.write(ping, <<~SH)
        #!/bin/sh
        echo "$*" > probe
        sleep 2
        echo complete > probe-finished
      SH
      File.chmod(0o700, ping)
      env = { "PATH" => "#{root}:#{ENV.fetch("PATH")}" }
      output, errors, status = Open3.capture3(env, shell, flags, command_flag, commands + script.sub("/sys/class/net", root), name, cidr, host, chdir: root)
      assert status.success?, errors
      assert_equal [
        "set --origin-hint 99-kitchen-static ethernets.uplink={dhcp4: false, addresses: [10.37.129.10/24]}",
        "apply",
      ], output.lines.map(&:strip)
      probe = File.join(root, "probe")
      100.times do
        break if File.exist?(probe) && !File.empty?(probe)

        sleep 0.01
      end
      assert_equal "-I eth0 -c 1 -w 1 10.37.129.2", File.read(probe).strip
      refute File.exist?(File.join(root, "probe-finished"))
    end
  end

  def with_network_driver(network, **options)
    Dir.mktmpdir do |root|
      driver = Kitchen::Driver::Parallels.new(box: "fixture.box", insert_key: false, kitchen_root: root, **options)
      transport = { name: "ssh" }
      def transport.connection(_state)
        self
      end

      def transport.wait_until_ready; end

      instance = Struct.new(:name, :transport).new("network", transport)
      token = "7ef7d82b-de62-477b-a5f9-3f0669fd569c"
      state = { parallels_token: token, parallels_uuid: token, parallels_import: true, parallels_network: network }
      vm = { "uuid" => token, "name" => "kitchen-network-#{token}", "status" => "running", "ip_configured" => "10.37.129.10" }

      account = Struct.new(:dir).new(root)
      Etc.stub(:getpwuid, account) do
        driver.stub(:instance, instance) do
          driver.stub(:static_host_adapter, "10.37.129.2") { yield driver, state, vm }
        end
      end
    end
  end
end

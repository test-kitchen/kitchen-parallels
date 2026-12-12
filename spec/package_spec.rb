# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "minitest/autorun"
require "minitest/mock"
require "stringio" unless defined?(StringIO)
require "kitchen/driver/parallels"

describe "kitchen-parallels package" do
  ESCAPED_KEY_OPTION = ('command="two ' + (92.chr * 2) + '" characters"').freeze
  PACKAGE_CLONE_ID = "778de327-950a-4515-a77a-9928c7322c9e".freeze
  MANAGED_PUBLIC_KEY = Kitchen::Box::SshBootstrap::INSECURE_ED25519
  RETAINED_SSH_LINE = "ssh-ed25519 operator-key with an unrelated ssh-ed25519 #{MANAGED_PUBLIC_KEY}".freeze

  it "requires an explicit Cinc Boxes URL before touching the VM" do
    with_package_vm(status: "running") do |driver, state, _, calls|
      error = assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
      assert_equal "Please set the publish URL for Cinc Boxes. Vagrant Cloud is no longer supported as a publishing option.", error.message
      assert_empty calls
    end
  end

  it "restores the running source before upload and reports the verified release" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    log = StringIO.new
    with_package_vm(status: "running", publishing: true, log: log) do |driver, state, root, calls, source|
      requests = []
      on_upload = lambda do
        calls << ["upload"]
        assert_match(%r{Uploading the Parallels box to https://boxes\.example}, log.string)
        refute_match(/Upload accepted/, log.string)
      end
      with_cinc_registry(requests, on_upload: on_upload) do
        release = driver.publish(state)
        endpoint = defined?(Kitchen::Box::Registry) ? "v1/box" : "v2/vagrant"
        assert_equal "https://boxes.example/api/#{endpoint}/local/test-box", release
      end
      uuid = state.fetch(:parallels_uuid)
      assert_operator(calls.index(["stop", uuid]), :<, calls.index { |args| args.first == "clone" })
      assert_operator calls.index(["start", uuid]), :<, calls.index(["upload"])
      assert_equal "running", source.fetch("status")
      assert_empty Dir.glob("*.box", base: root)
      refute Kitchen::StateFile.new(root, "default-ubuntu").read.key?(:parallels_publish_restart)
      assert_equal %w{POST POST PUT GET PUT PUT GET GET}, requests.map(&:method)
      assert_match(%r{Upload accepted.*Publishing Cinc Boxes release local/test-box 1\.0\.0}, log.string)
    end
  end

  it "restores the running source after a clone failure" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(status: "running", clone_failure: true, publishing: true) do |driver, state, root, calls, source|
      requests = []
      with_cinc_registry(requests) do
        assert_match(/Clone failed/, assert_raises(Kitchen::ActionFailed) { driver.publish(state) }.message)
      end
      assert_includes calls, ["start", state.fetch(:parallels_uuid)]
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      assert_equal "running", source.fetch("status")
      assert_equal %w{POST POST}, requests.map(&:method)
      refute Kitchen::StateFile.new(root, "default-ubuntu").read.key?(:parallels_publish_restart)
    end
  end

  it "keeps source recovery pending when an interrupted shutdown may still finish" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(status: "running", publishing: true, interrupt_shutdown: true) do |driver, state, root, calls, source|
      uuid = state.fetch(:parallels_uuid)
      state_file = Kitchen::StateFile.new(root, "default-ubuntu")
      with_cinc_registry([]) do
        assert_match(/Shutdown interrupted/, assert_raises(Kitchen::ActionFailed) { driver.publish(state) }.message)
      end
      assert_equal "running", source.fetch("status")
      assert_equal uuid, state_file.read[:parallels_publish_restart]

      with_cinc_registry([], deny_access: true) do
        assert_match(/HTTP 403/, assert_raises(Kitchen::ActionFailed) { driver.publish(state) }.message)
      end
      assert_equal uuid, state_file.read[:parallels_publish_restart]

      source["status"] = "stopped"
      with_cinc_registry([]) { driver.publish(state) }
      power_calls = calls.select { |args| %w{start stop}.include?(args.first) }
      assert_equal [["stop", uuid], ["start", uuid], ["stop", uuid], ["start", uuid]], power_calls
      refute state_file.read.key?(:parallels_publish_restart)
    end
  end

  it "preserves the previous checkpoint when atomic replacement fails" do
    with_package_vm do |driver, state, root, calls|
      File.stub(:rename, ->(*) { raise Errno::ENOSPC }) do
        assert_raises(Kitchen::ActionFailed) { driver.package(state) }
      end
      assert_equal state, Kitchen::StateFile.new(root, "default-ubuntu").read
      refute(calls.any? { |args| args.first == "clone" })
    end
  end

  it "retains the recovery record until staging removal succeeds" do
    with_package_vm(cpu_type: "unknown") do |driver, state, root|
      original = FileUtils.method(:remove_entry_secure)
      fail_stage = lambda do |path, *args|
        raise Errno::EACCES if File.basename(path).start_with?("kitchen-package-")

        original.call(path, *args)
      end
      FileUtils.stub(:remove_entry_secure, fail_stage) do
        assert_raises(Kitchen::ActionFailed) { driver.package(state) }
      end
      saved = Kitchen::StateFile.new(root, "default-ubuntu").read
      assert_equal PACKAGE_CLONE_ID, saved.dig(:parallels_publish_clone, :uuid)
      driver.destroy(saved)
      assert_empty Dir.glob("#{root}/.kitchen/parallels-*/kitchen-package-*")
    end
  end

  it "records local exports without injected credentials for recovery" do
    with_package_vm(metadata: :still_registered) do |driver, state, root|
      assert_raises(Kitchen::ActionFailed) { driver.package(state) }
      saved = Kitchen::StateFile.new(root, "default-ubuntu").read
      assert_equal PACKAGE_CLONE_ID, saved.dig(:parallels_publish_clone, :uuid)
    end
  end

  %i{missing_state unknown_state}.each do |problem|
    it "keeps an owned clone recoverable when cleanup receives #{problem}" do
      with_package_vm(injected_key: true, scrub_failure: true, metadata: problem) do |driver, state, root, calls|
        assert_raises(Kitchen::ActionFailed) { driver.package(state) }
        refute(calls.any? { |args| %w{stop unregister}.include?(args.first) })
        assert_equal 1, Dir.glob("#{root}/.kitchen/parallels-*/kitchen-package-*/*.pvm").size
        driver.destroy(Kitchen::StateFile.new(root, "default-ubuntu").read)
        assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      end
    end
  end

  it "retains the bundle when publishing cannot unregister its clone" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(metadata: :still_registered, publishing: true) do |driver, state, root, _, _|
      requests = []
      with_cinc_registry(requests) do
        error = assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
        assert_match(/Staging retained/, error.message)
      end
      state_with_clone = Kitchen::StateFile.new(root, "default-ubuntu").read
      assert_equal PACKAGE_CLONE_ID, state_with_clone.dig(:parallels_publish_clone, :uuid)
      assert_match(/still registered/, assert_raises(Kitchen::ActionFailed) { driver.destroy(state_with_clone) }.message)
      assert_equal 1, Dir.glob(File.join(root, ".kitchen", "parallels-*", "kitchen-package-*", "*.pvm", "config.pvs")).size
      assert_equal %w{POST POST}, requests.map(&:method)
    end
  end

  it "preserves a stopped source when the registry rejects the upload" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(publishing: true) do |driver, state, _, calls, source|
      requests = []
      with_cinc_registry(requests, reject_upload: true) do
        error = assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
        assert_match(/upload the Parallels archive.*HTTP 503/, error.message)
      end
      refute(calls.any? { |args| %w{start stop delete}.include?(args.first) })
      assert_equal "stopped", source.fetch("status")
      assert_equal %w{POST POST PUT GET PUT}, requests.map(&:method)
    end
  end

  it "reconciles an active release after losing the publish response without cloning again" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(publishing: true) do |driver, state, root, calls, _|
      requests = []
      with_cinc_registry(requests, lose_release_response: true) do
        error = assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
        assert_match(/publish the release.*HTTP 503/, error.message)
        assert_equal 1, Dir.glob(".kitchen/parallels-*/publish-*.box", base: root).size
        assert_match(%r{/api/(?:v1/box|v2/vagrant)/local/test-box\z}, driver.publish(state))
      end
      assert_equal(1, calls.count { |args| args.first == "clone" })
      assert_empty Dir.glob(".kitchen/parallels-*/publish-*.box", base: root)
      assert_equal %w{POST POST PUT GET PUT PUT POST POST GET GET}, requests.map(&:method)
    end
  end

  it "retains the archive if the consumer downloads different bytes" do
    skip unless defined?(Kitchen::Box::Package)

    with_package_vm(publishing: true) do |driver, state, root|
      with_cinc_registry([], corrupt: true) do
        assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
      end
      assert_equal 1, Dir.glob("#{root}/.kitchen/parallels-*/publish-*.box").size
    end
  end

  it "withholds success when the consumer cannot resolve the published box" do
    skip unless defined?(Kitchen::Box::Registry)

    with_package_vm(publishing: true) do |driver, state, root|
      with_cinc_registry([], wrong_name: true) do
        assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
      end
      assert_equal 1, Dir.glob("#{root}/.kitchen/parallels-*/publish-*.box").size
    end
  end

  it "reconciles an active release after retained archive cleanup fails" do
    skip unless defined?(Kitchen::Box::Package)

    with_package_vm(publishing: true) do |driver, state, root, calls|
      unlink = File.method(:unlink)
      blocked = lambda do |*paths|
        raise Errno::EACCES if File.basename(paths.first).start_with?("publish-")

        unlink.call(*paths)
      end
      with_cinc_registry([]) do
        File.stub(:unlink, blocked) { assert_raises(Kitchen::ActionFailed) { driver.publish(state) } }
        assert_match(%r{/local/test-box\z}, driver.publish(state))
      end
      assert_empty Dir.glob("#{root}/.kitchen/parallels-*/publish-*.box")
      assert_equal 1, (calls.count { |args| args.first == "clone" })
    end
  end

  it "rejects a replaced retry archive before any registry contact" do
    skip unless defined?(Kitchen::Box::Package)

    with_package_vm(publishing: true) do |driver, state, root|
      with_cinc_registry([], reject_upload: true) { assert_raises(Kitchen::ActionFailed) { driver.publish(state) } }
      archive = Dir.glob("#{root}/.kitchen/parallels-*/publish-*.box").fetch(0)
      File.binwrite(archive, "changed")
      requests = []
      with_cinc_registry(requests) { assert_raises(Kitchen::ActionFailed) { driver.publish(state) } }
      assert_empty requests
      File.unlink(archive)
      with_cinc_registry(requests) { assert_raises(Kitchen::ActionFailed) { driver.publish(state) } }
      assert_empty requests
    end
  end

  it "requires a new release version after the verified revision changes" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(publishing: true) do |driver, state, root, calls, _|
      requests = []
      with_cinc_registry(requests, reject_upload: true) do
        assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
        revision = state.merge(last_action_id: SecureRandom.uuid)
        Kitchen::StateFile.new(root, "default-ubuntu").write(revision)
        error = assert_raises(Kitchen::ActionFailed) { driver.publish(revision) }
        assert_match(/different verification.*new publish version/, error.message)
      end
      assert_equal(1, calls.count { |args| args.first == "clone" })
      assert_equal %w{POST POST PUT GET PUT}, requests.map(&:method)
    end
  end

  it "rejects an unauthorised namespace before touching the VM" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(status: "running", publishing: true) do |driver, state, _, calls, _|
      with_cinc_registry([], deny_access: true) do
        error = assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
        assert_match(/prepare the box.*HTTP 403/, error.message)
      end
      assert_empty calls
    end
  end

  it "refuses to export an instance with Kitchen-injected SSH access" do
    Dir.mktmpdir do |root|
      driver = Kitchen::Driver::Parallels.new(kitchen_root: root)
      driver.finalize_config!(Struct.new(:name, :logger, :state_path).new("default-ubuntu", Logger.new(File::NULL), File.join(root, ".kitchen/default-ubuntu.yml")))
      error = assert_raises(Kitchen::ActionFailed) do
        uuid = SecureRandom.uuid
        driver.package(parallels_token: uuid, parallels_uuid: uuid, parallels_generated_key: true)
      end
      assert_match(/Kitchen-injected SSH key/, error.message)
      refute_path_exists File.join(root, "default-ubuntu.box")
    end
  end

  it "packages a stopped instance as a private box and unregisters only its clone" do
    with_package_vm do |driver, state, root, calls|
      output = driver.package(state)
      assert_equal File.join(root, "default-ubuntu.box"), output
      assert_equal 0o600, File.stat(output).mode & 0o777
      Dir.mktmpdir do |destination|
        box = Kitchen::Box::LocalArchive.new(output, provider: "parallels")
        expected = { "provider" => "parallels" }
        expected["architecture"] = "arm64" if defined?(Kitchen::Box::Package)
        assert_equal(expected, box.extract(destination) { |*args| assert system(*args) })
        assert_path_exists Dir.glob(File.join(destination, "*.pvm", "config.pvs")).fetch(0)
      end
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      refute(calls.any? { |command, id| %w{delete unregister stop start set}.include?(command) && id == state[:parallels_uuid] })
      assert_empty Dir.glob(".kitchen/parallels-*/kitchen-package-*", base: root)
    end
  end

  it "removes only the recorded key from an isolated local export copy" do
    with_package_vm(injected_key: true) do |driver, state, root, calls|
      output = driver.package(state)
      assert_equal(["start", PACKAGE_CLONE_ID], calls.find { |args| args.first == "start" })
      assert_equal(["stop", PACKAGE_CLONE_ID], calls.find { |args| args.first == "stop" })
      guest_key = File.join(".ssh", "authorized_keys")
      source = Dir.glob(File.join(root, ".kitchen", "parallels-*", "source.pvm")).fetch(0)
      assert_includes File.read(File.join(source, "guest-home", guest_key)), MANAGED_PUBLIC_KEY
      Dir.mktmpdir do |destination|
        Kitchen::Box::LocalArchive.new(output, provider: "parallels").extract(destination) { |*args| assert system(*args) }
        exported = Dir.glob(File.join(destination, "*.pvm", "guest-home", guest_key)).fetch(0)
        assert_equal "#{RETAINED_SSH_LINE}\n", File.read(exported)
        assert_equal 0o640, File.stat(exported).mode & 0o777
      end
    end
  end

  it "refuses to export a generated key when the disposable copy contains snapshots" do
    with_package_vm(injected_key: true, snapshotted_clone: true) do |driver, state, root, calls|
      error = assert_raises(Kitchen::ActionFailed) { driver.package(state) }
      assert_match(/export copy containing snapshots/, error.message)
      refute(calls.any? { |args| args.first == "start" })
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      refute_path_exists File.join(root, "default-ubuntu.box")
    end
  end

  it "refuses to export when the guest SSH directory cannot be read" do
    skip "Root can read protected directories" if Process.uid.zero?

    with_package_vm(injected_key: true, inaccessible_ssh: true) do |driver, state, root, calls|
      error = assert_raises(Kitchen::ActionFailed) { driver.package(state) }
      assert_match(/Guest command failed/, error.message)
      assert_includes calls, ["stop", PACKAGE_CLONE_ID, "--kill"]
      refute_path_exists File.join(root, "default-ubuntu.box")
    end
  end

  it "withholds publication and stops the disposable copy when key removal fails" do
    skip "Shared packaging is unavailable on this Kitchen version" unless defined?(Kitchen::Box::Package)

    with_package_vm(injected_key: true, publishing: true, scrub_failure: true) do |driver, state, root, calls|
      requests = []
      with_cinc_registry(requests) do
        error = assert_raises(Kitchen::ActionFailed) { driver.publish(state) }
        assert_match(/Guest command failed/, error.message)
      end
      assert_includes calls, ["stop", PACKAGE_CLONE_ID, "--kill"]
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      assert_equal %w{POST POST}, requests.map(&:method)
      assert_empty Dir.glob(".kitchen/parallels-*/publish-*.box", base: root)
    end
  end

  it "publishes privately when the VM directory is on another volume" do
    with_package_vm(cpu_type: "unknown") do |driver, state, root|
      link = File.method(:link)
      crossing = lambda do |from, to|
        raise Errno::EXDEV if from.include?(".kitchen/") && File.dirname(to) == root

        link.call(from, to)
      end
      File.stub(:link, crossing) do
        assert_equal 0o600, File.stat(driver.package(state)).mode & 0o777
        assert_empty Dir.glob("#{root}/.kitchen-package-*.partial")
      end
    end
  end

  it "keeps legacy publication when Parallels CPU metadata has no confirmed architecture mapping" do
    with_package_vm(cpu_type: "unknown") do |driver, state, _, _|
      output = driver.package(state)
      Dir.mktmpdir do |destination|
        box = Kitchen::Box::LocalArchive.new(output, provider: "parallels")
        assert_equal({ "provider" => "parallels" }, box.extract(destination) { |*args| assert system(*args) })
      end
    end
  end

  it "rechecks source provenance after tar and withholds legacy publication on change" do
    with_package_vm(cpu_type: "unknown") do |driver, state, root, calls|
      state_file = Kitchen::StateFile.new(root, "default-ubuntu")
      archive = lambda do |*args|
        assert system(*args)
        state_file.write(state.merge(parallels_package_source_sha256: "b" * 64))
      end
      driver.stub(:command, archive) do
        assert_match(/package source provenance/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      end
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      refute_path_exists File.join(root, "default-ubuntu.box")
      assert_empty Dir.glob(".*-package-*", base: root)
    end
  end

  it "rechecks source provenance after tar and withholds shared publication on change" do
    skip "Shared packaging is unavailable on released Kitchen" unless defined?(Kitchen::Box::Package)

    with_package_vm do |driver, state, root, calls|
      state_file = Kitchen::StateFile.new(root, "default-ubuntu")
      archive = lambda do |*args|
        assert system(*args)
        state_file.write(state.merge(parallels_package_source_sha256: "b" * 64))
      end
      driver.stub(:command, archive) do
        assert_match(/package source provenance/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      end
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      refute_path_exists File.join(root, "default-ubuntu.box")
      assert_empty Dir.glob(".*-package-*", base: root)
    end
  end

  it "preserves an existing output and refuses a running VM" do
    with_package_vm(status: "running") do |driver, state, root, calls|
      output = File.join(root, "default-ubuntu.box")
      File.write(output, "previous package")
      assert_match(/already exists/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      assert_equal "previous package", File.read(output)
      assert_empty calls

      File.unlink(output)
      assert_match(/Shut down/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      refute_path_exists output
      refute(calls.any? { |command, _| command == "clone" })
    end
  end

  it "unregisters an incomplete clone without publishing an artifact" do
    with_package_vm(complete: false) do |driver, state, root, calls|
      assert_match(/missing config.pvs/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      refute_path_exists File.join(root, "default-ubuntu.box")
      assert_empty Dir.glob(".kitchen/parallels-*/kitchen-package-*", base: root)
    end
  end

  it "refuses a stopped instance whose SSH injection history is unknown" do
    with_package_vm do |driver, state, root, calls|
      state.delete(:parallels_key_injected)
      assert_match(/SSH injection history/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      refute_path_exists File.join(root, "default-ubuntu.box")
      assert_empty calls
    end
  end

  it "rejects a disk with a missing extent even when another extent is present" do
    with_package_vm(missing_extent: true) do |driver, state, root, calls|
      assert_match(/missing or external extents/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      refute_path_exists File.join(root, "default-ubuntu.box")
    end
  end

  it "unregisters an owned clone after Parallels reports a clone failure" do
    with_package_vm(clone_failure: true) do |driver, state, root, calls|
      assert_match(/Clone failed/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      refute_path_exists File.join(root, "default-ubuntu.box")
      assert_empty Dir.glob(".kitchen/parallels-*/kitchen-package-*", base: root)
    end
  end

  it "refuses a source_vm clone despite its local SSH injection flag" do
    with_package_vm do |driver, state, root, calls|
      state[:parallels_import] = false
      state.delete(:parallels_package_source_sha256)
      Kitchen::StateFile.new(root, "default-ubuntu").write(state)
      assert_match(/source provenance/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      assert_empty calls
    end
  end

  it "preserves the staging bundle when registration cannot be established" do
    %i{invalid_list invalid_details renamed}.each do |metadata|
      with_package_vm(metadata: metadata) do |driver, state, root, calls|
        assert_match(/Staging retained/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
        refute(calls.any? { |command, _| command == "unregister" })
        assert_equal 1, Dir.glob(File.join(root, ".kitchen/parallels-*/kitchen-package-*", "*.pvm", "config.pvs")).size
        refute_path_exists File.join(root, "default-ubuntu.box")
      end
    end
  end

  it "refuses a disconnected optical drive that still references an image" do
    with_package_vm(optical_image: "/host/installer.iso") do |driver, state, _, calls|
      assert_match(/Remove optical media/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      refute(calls.any? { |command, _| command == "clone" })
    end
  end

  it "rejects a clone that retains global host sharing" do
    with_package_vm(retain_sharing: true) do |driver, state, root, calls|
      assert_match(/host sharing was disabled/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      assert(calls.any? { |command, _, *args| command == "set" && args.include?("--shf-host-defined") })
      refute_path_exists File.join(root, "default-ubuntu.box")
    end
  end

  it "keeps the clone bundle if unregistration cannot be verified" do
    with_package_vm(metadata: :still_registered) do |driver, state, root, calls|
      assert_match(/Staging retained/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      assert_includes calls, ["unregister", PACKAGE_CLONE_ID]
      assert_equal 1, Dir.glob(File.join(root, ".kitchen/parallels-*/kitchen-package-*", "*.pvm", "config.pvs")).size
      refute_path_exists File.join(root, "default-ubuntu.box")
    end
  end

  it "requires the provenance record from the saved import" do
    with_package_vm do |driver, state, root, calls|
      state[:parallels_package_source_sha256] = "b" * 64
      assert_match(/source provenance/, assert_raises(Kitchen::ActionFailed) { driver.package(state) }.message)
      refute_path_exists File.join(root, "default-ubuntu.box")
      assert_empty calls
    end
  end

  it "rejects an unverified archive before registration" do
    Dir.mktmpdir do |root|
      source = File.join(root, "base.box")
      File.write(source, "unexpected archive bytes")
      driver = Kitchen::Driver::Parallels.new(kitchen_root: root, box: source, package_source_sha256: "a" * 64)
      instance = Struct.new(:name, :logger, :transport).new("default-ubuntu", Logger.new(File::NULL), { name: "ssh" })
      driver.finalize_config!(instance)
      inventory = ["list", "--all", "--full", "--output", "uuid,status,ip_configured,mac,name", "--json"]
      cli = lambda do |*args|
        assert_equal inventory, args
        "[]"
      end
      error = assert_raises(Kitchen::ActionFailed) do
        driver.stub(:prlctl, cli) do
          driver.create({})
        end
      end
      assert_match(/does not match driver.package_source_sha256/, error.message)
      refute Kitchen::StateFile.new(root, "default-ubuntu").read.key?(:parallels_package_source_sha256)
    end
  end

  def with_package_vm(status: "stopped", complete: true, missing_extent: false, clone_failure: false,
    metadata: nil, optical_image: nil, retain_sharing: false, cpu_type: "arm", publishing: false, interrupt_shutdown: false,
    log: File::NULL, injected_key: false, scrub_failure: false, snapshotted_clone: false, inaccessible_ssh: false)
    Dir.mktmpdir do |root|
      config = { kitchen_root: root }
      config.merge!(publish_url: "https://boxes.example", publish_box: "local/test-box", publish_version: "1.0.0") if publishing
      driver = Kitchen::Driver::Parallels.new(config)
      instance = Struct.new(:name, :logger, :transport, :state_path).new(
        "default-ubuntu", Logger.new(log), { name: "ssh" }, File.join(root, ".kitchen", "default-ubuntu.yml")
      )
      driver.finalize_config!(instance)
      token = SecureRandom.uuid
      state = {
        parallels_token: token, parallels_uuid: token, parallels_name: "kitchen-source", parallels_key_injected: false,
        parallels_import: true, parallels_package_source_sha256: "a" * 64, last_action: "verify", last_action_id: SecureRandom.uuid
      }
      if injected_key
        state[:parallels_key_injected] = true
        state[:parallels_injected_keys] = [{ user: "vagrant", home: "/home/vagrant", blob: MANAGED_PUBLIC_KEY }]
      end
      Kitchen::StateFile.new(root, "default-ubuntu").write(state)
      source = { "uuid" => token, "name" => "kitchen-source", "status" => status }
      source_bundle = File.join(root, ".kitchen", "parallels-#{token}", "source.pvm")
      create_bundle(source_bundle)
      if injected_key
        guest_dir = File.join(source_bundle, "guest-home", ".ssh")
        FileUtils.mkdir_p(guest_dir)
        File.write(File.join(guest_dir, "authorized_keys"), <<~KEYS)
          command="do something" ssh-ed25519 #{MANAGED_PUBLIC_KEY} kitchen
          #{ESCAPED_KEY_OPTION} ssh-ed25519 #{MANAGED_PUBLIC_KEY} kitchen
          ssh-ed25519 #{MANAGED_PUBLIC_KEY}\r
          #{RETAINED_SSH_LINE}
        KEYS
        File.chmod(0o640, File.join(guest_dir, "authorized_keys"))
      end
      clone = nil
      adapter_enabled = true
      clone_bundle = nil
      calls = []
      cli = lambda do |*args, **_options|
        calls << args
        case args.first
        when "list"
          if args.include?("--info")
            bundle = args[1] == token ? source_bundle : clone_bundle
            return JSON.generate([{ "Home" => [] }]) if args[1] == PACKAGE_CLONE_ID && metadata == :invalid_details

            info = {
              "ID" => args[1],
              "External boot device" => "",
              "Restore Image" => "",
              "Host Shared Folders" => { "enabled" => false },
              "Host defined sharing" => retain_sharing ? "Home" : "Off",
              "Shared Profile" => { "enabled" => false },
              "SmartMount" => { "enabled" => false },
              "Miscellaneous Sharing" => { "Shared cloud" => "off" },
              "Advanced" => { "Public SSH keys synchronization" => "off" },
              "State" => args[1] == token ? source["status"] : clone["status"],
              "OS" => "ubuntu",
              "Home" => bundle,
              "Hardware" => { "cpu" => { "type" => cpu_type, "mode" => "64" }, "hdd0" => { "image" => File.join(bundle, "disk.hdd") } },
            }
            info["Hardware"]["net0"] = { "enabled" => args[1] == token || adapter_enabled } if injected_key
            if optical_image
              info["Hardware"]["cdrom0"] = { "image" => optical_image, "state" => "disconnected" }
            end
            if %i{missing_state unknown_state}.include?(metadata) && calls.any? { |call| call.first == "exec" }
              metadata == :missing_state ? info.delete("State") : info["State"] = "unknown"
              metadata = nil
            end
            JSON.generate([info])
          else
            return JSON.generate([source, nil]) if clone && metadata == :invalid_list

            JSON.generate([source, clone].compact)
          end
        when "clone"
          name = args[args.index("--name") + 1]
          clone_bundle = File.join(args[args.index("--dst") + 1], "#{name}.pvm")
          create_bundle(clone_bundle, complete: complete)
          if injected_key
            FileUtils.cp_r(File.join(source_bundle, "guest-home"), File.join(clone_bundle, "guest-home"))
          end
          clone = { "uuid" => PACKAGE_CLONE_ID, "name" => metadata == :renamed ? "renamed" : name, "status" => "stopped" }
          File.unlink(File.join(clone_bundle, "disk.hdd", "second.hds")) if missing_extent
          if clone_failure
            clone["status"] = "suspended"
            raise Kitchen::ActionFailed, "Clone failed after registration"
          end
        when "start", "stop"
          if args[1] == PACKAGE_CLONE_ID
            refute adapter_enabled if args.first == "start"
            clone["status"] = args.first == "start" ? "running" : "stopped"
            next
          end
          assert_equal token, args[1]
          if args.first == "stop" && interrupt_shutdown
            interrupt_shutdown = false
            raise Kitchen::ActionFailed, "Shutdown interrupted"
          end

          source["status"] = args.first == "start" ? "running" : "stopped"
        when "snapshot-list"
          assert_equal PACKAGE_CLONE_ID, args[1]
          snapshotted_clone ? JSON.generate("{#{SecureRandom.uuid}}" => { "state" => "stopped", "current" => true }) : ""
        when "set"
          if args[2] == "--device-set" && args[3] == "net0"
            assert_equal PACKAGE_CLONE_ID, args[1]
            adapter_enabled = args.last == "--enable"
          end
        when "exec"
          assert_equal PACKAGE_CLONE_ID, args[1]
          assert_equal "running", clone["status"]
          raise Kitchen::ActionFailed, "Guest command failed" if scrub_failure

          guest_args = Shellwords.split(args[2]).drop_while { |argument| argument != "-c" }
          assert_equal "/home/vagrant", guest_args[3]
          home = File.realpath(File.join(clone_bundle, "guest-home"))
          guest_args[3] = home
          ssh_directory = File.join(home, ".ssh")
          File.chmod(0o400, ssh_directory) if inaccessible_ssh
          begin
            unless system({ "HOME" => home, "PATH" => linux_stat_path(root) }, "/bin/sh", *guest_args)
              raise Kitchen::ActionFailed, "Guest command failed"
            end
          ensure
            File.chmod(0o700, ssh_directory) if inaccessible_ssh
          end
        when "delete"
          assert_equal token, args[1]
        when "unregister"
          clone = nil unless metadata == :still_registered
        else
          flunk "Unexpected Parallels command: #{args.inspect}"
        end
      end
      driver.stub(:prlctl, cli) { yield driver, state, root, calls, source }
    end
  end

  def linux_stat_path(root)
    return ENV.fetch("PATH") unless RUBY_PLATFORM.include?("darwin")

    bin = File.join(root, "linux-bin")
    FileUtils.mkdir_p(bin)
    File.write(File.join(bin, "stat"), "#!/bin/sh\nexec /usr/bin/stat -f %l \"$3\"\n")
    File.chmod(0o700, File.join(bin, "stat"))
    "#{bin}:#{ENV.fetch("PATH")}"
  end

  def with_cinc_registry(requests, reject_upload: false, on_upload: nil, lose_release_response: false, deny_access: false, wrong_name: false, corrupt: false)
    active = false
    archive_data = nil
    checksum = nil
    origin = "https://boxes.example"
    token = "disposable-test-token"
    upload = "/api/v2/upload/#{"a" * 64}"
    variant = "/api/v2/box/local/test-box/version/1.0.0/provider/parallels/arm64"
    registry = self
    response_for = lambda do |request|
      requests << request
      body = case request.path
             when "/api/v2/box/local/test-box/versions"
               { version: "1.0.0", status: active ? "active" : "unreleased" }
             when variant
               attributes = JSON.parse(request.body).fetch("provider")
               checksum = attributes.fetch("checksum")
               registry.assert_equal "sha256", attributes.fetch("checksum_type")
               registry.assert_match(/\A[a-f0-9]{64}\z/, checksum)
               {}
             when "#{variant}/upload"
               { upload_path: origin + upload }
             when upload
               on_upload&.call
               registry.assert_nil request["Authorization"]
               uploaded = StringIO.new
               IO.copy_stream(request.body_stream, uploaded)
               archive_data = uploaded.string
               registry.assert_equal checksum, Digest::SHA256.hexdigest(archive_data)
               {}
             when "/api/v2/box/local/test-box/version/1.0.0/release"
               active = true
               {}
             when "/api/v2/boxes", "/artifacts/#{checksum}.box"
               {}
             when "/api/v2/vagrant/local/test-box", "/api/v1/box/local/test-box"
               registry.assert_nil request["Authorization"]
               { name: wrong_name ? "wrong/box" : "local/test-box", versions: [{ version: "1.0.0", status: "active",
                                                                                 providers: [{ name: "parallels", architecture: "arm64", checksum_type: "sha256",
                                                                                               checksum: checksum, url: "#{origin}/artifacts/#{checksum}.box" }] }] }
             else
               registry.flunk "Unexpected registry path #{request.path}"
             end
      if request.path.start_with?("/api/v2/box")
        registry.assert_equal "Bearer #{token}", request["Authorization"]
      end
      response = if (request.path == upload && reject_upload) || (request.path.end_with?("/release") && lose_release_response)
                   Net::HTTPServiceUnavailable.new("1.1", "503", "Unavailable")
                 elsif deny_access
                   Net::HTTPForbidden.new("1.1", "403", "Forbidden")
                 else
                   Net::HTTPOK.new("1.1", "200", "OK")
                 end
      response.instance_variable_set(:@read, true)
      response.body = JSON.generate(body)
      response
    end
    client = Struct.new(:use_ssl, :verify_mode, :open_timeout, :read_timeout, :write_timeout, :max_retries).new
    client.define_singleton_method(:request) do |request, &block|
      registry.assert use_ssl
      registry.assert_equal OpenSSL::SSL::VERIFY_PEER, verify_mode
      response = response_for.call(request)
      if block
        response.define_singleton_method(:read_body) { |&writer| writer.call(corrupt ? "broken" : archive_data) }
        block.call(response)
      end
      response
    end
    client.define_singleton_method(:use_ssl?) { use_ssl }
    client.define_singleton_method(:request_get) do |path, headers, &block|
      response = response_for.call(Net::HTTP::Get.new(path, headers))
      payload = if path.start_with?("/artifacts/")
                  corrupt ? "broken" : archive_data
                else
                  response.body
                end
      response.define_singleton_method(:read_body) { |&writer| writer.call(payload) }
      block.call(response)
    end
    previous = ENV["KITCHEN_CINC_BOXES_TOKEN"]
    ENV["KITCHEN_CINC_BOXES_TOKEN"] = token
    Net::HTTP.stub(:new, client) { yield }
  ensure
    ENV["KITCHEN_CINC_BOXES_TOKEN"] = previous
  end

  def create_bundle(bundle, complete: true)
    disk = File.join(bundle, "disk.hdd")
    FileUtils.mkdir_p(disk)
    File.write(File.join(disk, "DiskDescriptor.xml"), <<~XML)
      <Parallels_disk_image>
        <StorageData>
          <Storage>
            <Image><File>disk.hds</File></Image>
            <Image><File>second.hds</File></Image>
          </Storage>
        </StorageData>
      </Parallels_disk_image>
    XML
    File.write(File.join(disk, "disk.hds"), "extent")
    File.write(File.join(disk, "second.hds"), "second extent")
    File.write(File.join(bundle, "config.pvs"), "<config/>") if complete
  end
end

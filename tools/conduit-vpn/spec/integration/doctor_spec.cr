require "../spec_helper"

# Conduit's own checks, as ReleaseKit's forwarder runs them once its doctor
# has ended with STATUS.
private def own_checks(sandbox : SpecHelper::Sandbox, extra_env : Hash(String, String?) = {} of String => String?,
                       status : Int32 = 0) : SpecHelper::Result
  SpecHelper.run(sandbox, [ConduitVPN::Commands::Doctor::ENTRY, status.to_s], extra_env)
end

# The doctor plain and then with --json, beside a stand-in helper whose one
# check is ok: the same checks and exit status either way.
private def json_checks(sandbox : SpecHelper::Sandbox, exit_code : Int32,
                        extra_env : Hash(String, String?) = {} of String => String?) : Array(JSON::Any)
  sandbox.respond("list-profiles", %([{"profile-name": "Alpha"}]))
  program = sandbox.install(%(echo "ok   the install record"; echo "All 1 checks are ok."))

  plain = SpecHelper.run(sandbox, ["doctor"], extra_env, program)
  result = SpecHelper.run(sandbox, ["doctor", "--json"], extra_env, program)

  {plain.exit_code, result.exit_code}.should eq({exit_code, exit_code})
  result.stderr.should be_empty
  report = JSON.parse(result.stdout)
  report["app"].should eq("Conduit")
  report["ok"].should eq(exit_code.zero?)

  checks = report["checks"].as_a
  lines = checks.map { |check| "#{check["level"].as_s.ljust(4)} #{check["detail"]}" }
  lines.should eq(plain.stdout.lines.select(/^(ok|info|warn|off) /))
  checks.map(&.["part"].as_s).should eq(["install"] + ["app"] * (checks.size - 1))
  checks
end

describe "doctor" do
  it "runs ReleaseKit's doctor beside it, then its own checks" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", "[]")
      program = sandbox.install(%(echo "helper $*"))

      result = SpecHelper.run(sandbox, ["doctor"], program: program)

      result.exit_code.should eq(0)
      result.stdout.should start_with("helper --doctor\n\nok")
      result.stdout.should contain("client responds")
      result.stderr.should be_empty
    end
  end

  it "exits with ReleaseKit's status when its own checks pass, having run them" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", "[]")
      program = sandbox.install("exit 1")

      result = SpecHelper.run(sandbox, ["doctor"], program: program)

      result.exit_code.should eq(1)
      result.stdout.should contain("client responds")
      result.stdout.should_not match(/^off/m)
    end
  end

  it "prints both parts as JSON with --json" do
    SpecHelper.sandbox do |sandbox|
      checks = json_checks(sandbox, exit_code: 0)

      checks.size.should eq(1 + 6)
      checks.last["detail"].should eq("profiles: 1 installed")
      checks.none? { |check| check["level"] == "off" }.should be_true
    end
  end

  it "says in the JSON which of its own checks is off, exiting 1" do
    SpecHelper.sandbox do |sandbox|
      checks = json_checks(sandbox, exit_code: 1,
        extra_env: {"CONDUIT_CLIENT_PATH" => "/nonexistent/aws-vpn-client"} of String => String?)

      off = checks.select { |check| check["level"] == "off" }
      off.map(&.["detail"]).should eq(["client binary: not found at /nonexistent/aws-vpn-client"])
    end
  end

  it "passes on a working setup" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", <<-JSON)
      [{"profile-name": "Alpha"}, {"profile-name": "Bravo"}]
      JSON

      result = own_checks(sandbox)

      result.exit_code.should eq(0)
      result.stdout.should contain("client binary")
      result.stdout.should contain("client home")
      result.stdout.should contain("2 installed")
      result.stdout.should_not match(/^off/m)
    end
  end

  # Diagnostic output is the single most likely thing to be pasted somewhere
  # public, so it reports how many profiles exist and never which.
  it "counts profiles without naming them" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", <<-JSON)
      [{"profile-name": "Alpha"}, {"profile-name": "Prod-Bravo"}]
      JSON

      result = own_checks(sandbox)

      result.stdout.should contain("2 installed")
      result.stdout.should_not contain("Alpha")
      result.stdout.should_not contain("Prod-Bravo")
    end
  end

  it "fails when the client is not installed" do
    SpecHelper.sandbox do |sandbox|
      result = own_checks(sandbox, {"CONDUIT_CLIENT_PATH" => "/nonexistent/aws-vpn-client"} of String => String?)

      result.exit_code.should eq(1)
      result.stdout.should match(/^off  client binary: not found/m)
    end
  end

  it "fails when the client home is reached through a symlink" do
    SpecHelper.sandbox do |sandbox|
      elsewhere = sandbox.root / "elsewhere"
      Dir.mkdir_p(elsewhere.to_s)
      Dir.mkdir_p(sandbox.client_home.to_s)
      File.symlink(elsewhere.to_s, (sandbox.client_home / ".config").to_s)

      result = own_checks(sandbox)

      result.exit_code.should eq(1)
      result.stdout.should match(/^off  client home: .*symlink/m)
    end
  end

  it "reports what the client said when it refuses to answer" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond(
        "list-profiles",
        %({"status": "Error", "message": "Daemon unavailable"}),
      )

      result = own_checks(sandbox, {"FAKE_VPN_EXIT_LIST_PROFILES" => "1"} of String => String?)

      result.exit_code.should eq(1)
      result.stdout.should contain("Daemon unavailable")
    end
  end

  # Conduit does not provision profiles, so an empty list is a legitimate
  # state that simply leaves nothing to connect to.
  it "warns rather than fails when no profiles are installed" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", "[]")

      result = own_checks(sandbox)

      result.exit_code.should eq(0)
      result.stdout.should match(/^warn profiles: none installed/m)
    end
  end

  # Every problem at once, rather than only the first: whoever is fixing this
  # wants the whole list. Under the blank line that parts them from
  # ReleaseKit's.
  it "reports later checks even after an earlier one passes" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", "[]")

      result = own_checks(sandbox)

      result.stdout.lines.size.should eq(1 + 6)
    end
  end

  # Says why the last session ended, when the client ended it for a reason —
  # the line that distinguishes "this machine is misconfigured" from "the
  # client stopped a working tunnel on purpose".
  #
  # Reported even when there is nothing to report, like every other check
  # here: one that appears only on failure is one nobody knows exists until
  # the day it does.
  it "reports the last teardown, and says so when there was none" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", "[]")

      result = own_checks(sandbox)

      result.stdout.should contain("last teardown")
      result.stdout.should contain("none recorded")
    end
  end

  # A warning is not a reason to stop looking. Gating the client checks on
  # "everything so far passed" meant an unrelated advisory silenced them.
  it "keeps checking the client even when an advisory check warns" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", %([{"profile-name": "Alpha"}]))

      result = own_checks(sandbox)

      result.stdout.should contain("client responds")
      result.stdout.should contain("1 installed")
    end
  end

  it "stops short of asking the client anything once a precondition fails" do
    SpecHelper.sandbox do |sandbox|
      result = own_checks(sandbox, {"CONDUIT_CLIENT_PATH" => "/nonexistent/aws-vpn-client"} of String => String?)

      result.stdout.should match(/^off/m)
      result.stdout.should_not contain("client responds")
      sandbox.calls.should be_empty
    end
  end

  it "prints ~ for the home folder, as HOME names it or with links resolved" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", "[]")
      linked = sandbox.root / "linked-home"
      File.symlink(sandbox.root.to_s, linked.to_s)

      {sandbox.root, linked}.each do |home|
        result = own_checks(sandbox, {"HOME" => home.to_s} of String => String?)

        result.stdout.should contain("~/client-home")
        result.stdout.should_not contain(sandbox.root.to_s)
      end
    end
  end

  it "prints ~ for the home folder only where it is a whole path" do
    SpecHelper.sandbox do |sandbox|
      sandbox.respond("list-profiles", "[]")
      home = (sandbox.root / "me").to_s

      result = own_checks(sandbox, {"HOME" => home, "CONDUIT_CLIENT_HOME" => home} of String => String?)
      result.stdout.should match(/client home: ~$/m)

      ["#{home}2/client", "#{sandbox.root}/backup#{home}/client"].each do |other|
        result = own_checks(sandbox, {"HOME" => home, "CONDUIT_CLIENT_PATH" => other} of String => String?)
        result.stdout.should contain("not found at #{other}")
      end
    end
  end

  describe "--explain" do
    it "describes the address-translation failure and names the workaround" do
      SpecHelper.sandbox do |sandbox|
        result = SpecHelper.run(sandbox, ["doctor", "--explain"])

        result.exit_code.should eq(0)
        result.stdout.should contain("NAT64")
        result.stdout.should contain("networksetup")
        sandbox.calls.should be_empty
      end
    end
  end
end

require "../spec_helper"

# Conduit's own checks, as ReleaseKit's forwarder runs them once its doctor
# has ended with STATUS.
private def own_checks(sandbox : SpecHelper::Sandbox, extra_env : Hash(String, String?) = {} of String => String?,
                       status : Int32 = 0) : SpecHelper::Result
  SpecHelper.run(sandbox, [ConduitVPN::Commands::Doctor::ENTRY, status.to_s], extra_env)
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
      result.stdout.should_not contain("FAIL")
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
      result.stdout.should_not contain("FAIL")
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
      result.stdout.should contain("FAIL")
      result.stdout.should contain("not found")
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
      result.stdout.should contain("FAIL")
      result.stdout.should contain("symlink")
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
      result.stdout.should contain("warn")
      result.stdout.should contain("none installed")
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

      result.stdout.should contain("FAIL")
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
      result.stdout.should match(/client home +~$/m)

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

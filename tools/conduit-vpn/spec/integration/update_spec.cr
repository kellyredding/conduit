require "../spec_helper"

# ReleaseKit's forwarder test, run on the dev binary by the root `make check`,
# holds `update` and `doctor` to what every app's must do. This is only what
# that test can't see.
describe "conduit-vpn update" do
  # /bin/bash always starts where the forwarder test runs.
  it "has ReleaseKit's own line, word for word, for a /bin/bash that can't be started" do
    kit = File.expand_path("../../../../vendor/ReleaseKit/scripts/update-forward.sh", __DIR__)
    said = IO::Memory.new
    Process.run("/bin/bash", ["-c", %(. "$1" && rk_update_forward_no_bash_line Conduit), "bash", kit], output: said)
    ConduitVPN::Forwarder::NO_BASH.should eq(said.to_s)
  end

  it "is listed in the usage" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.run(sandbox, ["--help"]).stdout.should match(/^  update\s+Install the latest release/m)
    end
  end
end

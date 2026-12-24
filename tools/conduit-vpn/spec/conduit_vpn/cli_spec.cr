require "../spec_helper"

describe "ConduitVPN::CLI.exit_code_for" do
  it "passes an exit code on, and reports a signal as 128 + the signal" do
    exited = Process.run("sh", ["-c", "exit 7"])
    ConduitVPN::CLI.exit_code_for(exited).should eq(7)
    signalled = Process.run("sh", ["-c", "kill -TERM $$"])
    ConduitVPN::CLI.exit_code_for(signalled).should eq(128 + Signal::TERM.value)
  end
end

describe "ConduitVPN::VERSION" do
  it "is the repository's VERSION, which shard.yml repeats" do
    root = Path.new(File.expand_path("../../../..", __DIR__))
    version = File.read(root / "VERSION").strip
    ConduitVPN::VERSION.should eq(version)
    shard = File.read_lines(root / "tools" / "conduit-vpn" / "shard.yml")
    shard.find(&.starts_with?("version: ")).should eq("version: #{version}")
  end
end

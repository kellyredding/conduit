require "../spec_helper"

private AUDIT = File.expand_path("../../../../scripts/check-disclosure.sh", __DIR__)

# Made up, and joined here so the audit does not refuse this file.
private AUTHOR   = "author@" + "example.com"
private STRANGER = "stranger@" + "example.com"

# Runs the audit over a throwaway repository holding notes.txt, whose package
# metadata names AUTHOR and whose denylist holds one word, zebrafish.
private def audit(notes : String, args : Array(String) = [] of String, path : String? = ENV["PATH"]?) : SpecHelper::Result
  SpecHelper.sandbox do |sandbox|
    repo = sandbox.root / "repo"
    SpecHelper.write_executable(repo / "scripts" / "check-disclosure.sh", File.read(AUDIT))
    Dir.mkdir_p(repo / "tools" / "conduit-vpn")
    File.write(repo / "tools" / "conduit-vpn" / "shard.yml", "authors:\n  - Made Up <#{AUTHOR}>\n")
    File.write(repo / "notes.txt", notes)
    File.write(sandbox.root / "denylist.txt", "zebrafish\n")
    Process.run("git", ["init", "-q", repo.to_s]).success?.should be_true
    Process.run("git", ["-C", repo.to_s, "add", "-A"]).success?.should be_true

    stdout = IO::Memory.new
    stderr = IO::Memory.new
    env = {"PATH" => path, "CONDUIT_DENYLIST" => (sandbox.root / "denylist.txt").to_s} of String => String?
    status = Process.run((repo / "scripts" / "check-disclosure.sh").to_s, args,
      env: env, output: stdout, error: stderr, chdir: repo.to_s)
    SpecHelper::Result.new(stdout.to_s, stderr.to_s, status.exit_code? || 1)
  end
end

describe "the disclosure audit" do
  it "says clean when it searched and found nothing, the author's own address aside" do
    result = audit("written by #{AUTHOR}\n")
    result.exit_code.should eq(0)
    result.stdout.should contain("  clean\n")
  end

  it "refuses without ripgrep rather than say clean" do
    result = audit("a zebrafish\n", path: "/usr/bin:/bin")
    result.exit_code.should eq(2)
    result.stderr.should contain("ripgrep (rg) is not installed")
    result.stdout.should_not contain("clean")
  end

  it "finds another address beside the author's, and prints neither" do
    result = audit("from #{AUTHOR} to #{STRANGER}\n")
    result.exit_code.should eq(1)
    result.stdout.should contain("  email address\n    notes.txt:1\n")
    result.stdout.should_not contain("@")
  end

  it "prints where a denylisted term is, never the line" do
    result = audit("fine\na Zebrafish\n")
    result.exit_code.should eq(1)
    result.stdout.should contain("  denylisted term\n    notes.txt:2\n")
    result.stdout.downcase.should_not contain("zebrafish")
  end

  it "does not repeat an argument that is not a file" do
    result = audit("fine\n", ["--file", "a zebrafish"])
    result.exit_code.should eq(2)
    result.stderr.should eq("check-disclosure.sh: --file path 1 is not a file\n")
  end
end

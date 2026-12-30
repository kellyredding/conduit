require "../spec_helper"

private AUDIT = File.expand_path("../../../../scripts/check-disclosure.sh", __DIR__)

# Made up, and joined here so the audit does not refuse this file.
private AUTHOR   = "author@" + "example.com"
private STRANGER = "stranger@" + "example.com"
private VAULT    = "op:/" + "/"

# The SHA-256 of AUTHOR, which stands in for the real one's.
private AUTHOR_SHA256 = "b0eda69977c26118feff17875d53376006568bcbcde5ca0c916d01f05c281436"

# Runs the audit, allowing AUTHOR, over a throwaway repository holding
# notes.txt, whose package metadata names METADATA and whose denylist holds one
# word, zebrafish.
private def audit(notes : String, args : Array(String) = [] of String, path : String? = ENV["PATH"]?,
                  metadata : String = AUTHOR) : SpecHelper::Result
  SpecHelper.sandbox do |sandbox|
    repo = sandbox.root / "repo"
    script = File.read(AUDIT).sub(/^AUTHOR_SHA256="[0-9a-f]{64}"$/m, %(AUTHOR_SHA256="#{AUTHOR_SHA256}"))
    script.should contain(AUTHOR_SHA256)
    SpecHelper.write_executable(repo / "scripts" / "check-disclosure.sh", script)
    Dir.mkdir_p(repo / "tools" / "conduit-vpn")
    File.write(repo / "tools" / "conduit-vpn" / "shard.yml", "authors:\n  - Made Up <#{metadata}>\n")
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

  it "finds another address in the package metadata" do
    result = audit("fine\n", metadata: STRANGER)
    result.exit_code.should eq(1)
    result.stdout.should contain("  email address\n    tools/conduit-vpn/shard.yml:2\n")
    result.stdout.should_not contain("@")
  end

  it "allows ReleaseKit's vault variables by exact name, and no other" do
    audit("#{VAULT}$rkkn_vault_id/x #{VAULT}$rkkn_vault_name/x #{VAULT}$rksi_vault/x\n").exit_code.should eq(0)

    result = audit("#{VAULT}$rksi_vault/x\n#{VAULT}$rksi_vaults/x\n#{VAULT}$rksi_vault/x #{VAULT}Zebra/x\n")
    result.exit_code.should eq(1)
    result.stdout.should contain("not a placeholder\n    notes.txt:2\n    notes.txt:3\n")
    result.stdout.should_not contain("Zebra")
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

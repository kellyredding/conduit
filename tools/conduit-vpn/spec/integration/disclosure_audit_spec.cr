require "../spec_helper"

private AUDIT = File.expand_path("../../../../scripts/check-disclosure.sh", __DIR__)

# Made up, and joined here so the audit does not refuse this file.
private FINDS = {
  "network address literal"                                  => ["192.0" + ".2.7"],
  "routed range (CIDR)"                                      => ["192.0" + ".2.0/24"],
  "email address"                                            => ["someone@" + "example.com"],
  "cloud account identifier"                                 => ["123456" + "789012"],
  "cloud resource name"                                      => ["arn:" + "aws:iam"],
  "internal hostname"                                        => ["build." + "internal", "build." + "corp", "build." + "intranet"],
  "1Password reference to a vault that is not a placeholder" => [
    "op:/" + "/Zebra/x", "op:/" + "/zebra/x", "op:/" + "/$rksi_vaults/x",
  ],
  "1Password account address that is not a placeholder" => [
    "my" + ".1password.com", "zebra" + ".1password.eu",
  ],
}

private ALLOWED = [
  "0.0.0.0", "127.0.0.1", "255.255.255.255",
  "op://VAULT/ITEM", "op://<vault>/<item>", "op://…/x", "op://Example Vault/x", "op://[^/]+/x", "op://(.+)/x",
  "op://$rkkn_vault_id/x", "op://$rkkn_vault_name/x", "op://$rksi_vault/x",
  "example.1password.com", "<account>.1password.ca",
]

# Runs the audit over a throwaway repository holding NOTES, in a home folder
# whose private list holds LIST.
private def audit(notes : String, list : String = "zebrafish", named : String? = nil) : SpecHelper::Result
  SpecHelper.sandbox do |sandbox|
    repo = sandbox.root / "repo"
    SpecHelper.write_executable(repo / "scripts" / "check-disclosure.sh", File.read(AUDIT))
    File.write(repo / "notes.txt", notes)
    Dir.mkdir_p(sandbox.root / ".conduit")
    File.write(sandbox.root / ".conduit" / "denylist.txt", "#{list}\n")
    File.write(sandbox.root / "named.txt", "#{named}\n")
    Process.run("git", ["init", "-q", repo.to_s]).success?.should be_true

    stdout = IO::Memory.new
    stderr = IO::Memory.new
    env = {
      "HOME"               => sandbox.root.to_s,
      "CONDUIT_DENYLIST"   => named ? (sandbox.root / "named.txt").to_s : nil,
      "RK_NO_PRIVATE_LIST" => nil,
    } of String => String?
    status = Process.run((repo / "scripts" / "check-disclosure.sh").to_s, env: env, output: stdout, error: stderr)
    SpecHelper::Result.new(stdout.to_s, stderr.to_s, ConduitVPN::CLI.exit_code_for(status))
  end
end

describe "the disclosure audit" do
  FINDS.each do |kind, texts|
    it "finds a #{kind}, and prints only its place" do
      result = audit("fine\n#{texts.join("\n")}\n")
      result.exit_code.should eq(1)
      places = texts.map_with_index(2) { |_, line| "    notes.txt:#{line}\n" }.join
      result.stdout.should contain("\n  #{kind}\n#{places}")
      texts.each { |text| result.stdout.should_not contain(text) }
    end
  end

  it "allows its placeholders, and the addresses that name no network" do
    result = audit(ALLOWED.join("\n") + "\n")
    result.stdout.should end_with("\nclean\n")
    result.exit_code.should eq(0)
  end

  it "reads the private list in ~/.conduit, as patterns in any case" do
    result = audit("fine\na ZebraFinch\n", list: "zebra(fish|finch)")
    result.exit_code.should eq(1)
    result.stdout.should contain("\n  denylisted term (line 1 of the list)\n    notes.txt:2\n")
    result.stdout.downcase.should_not contain("zebrafinch")
  end

  it "reads the list CONDUIT_DENYLIST names in its place" do
    result = audit("a wombat\na zebrafish\n", named: "wombat")
    result.exit_code.should eq(1)
    result.stdout.should contain("\n  denylisted term (line 1 of the list)\n    notes.txt:1\n")
    result.stdout.should_not contain("notes.txt:2")
  end
end

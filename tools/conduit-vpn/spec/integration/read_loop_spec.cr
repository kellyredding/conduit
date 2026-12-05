require "../spec_helper"

describe "conduit-vpn inside a shell read loop" do
  it "leaves the loop's stdin pipe readable" do
    SpecHelper.sandbox do |sandbox|
      result = SpecHelper.run_in_read_loop(sandbox, ["version"])

      result.stdout.should eq("got one\ngot two\ngot three\n")
      result.stderr.should_not contain("read error")
    end
  end
end

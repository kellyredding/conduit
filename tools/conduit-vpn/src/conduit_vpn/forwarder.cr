module ConduitVPN
  # Hands `update` and `doctor` to ReleaseKit's releasekit-update beside this
  # program, through ReleaseKit's own forwarder, its update-forward.sh run as
  # bash's command (its README, "A program in another language"): bash takes
  # this process, finds the helper, says the kit's lines when it can't run it,
  # and waits it out as its child.
  module Forwarder
    extend self

    SCRIPT = {{ read_file("#{__DIR__}/../../../../vendor/ReleaseKit/scripts/update-forward.sh") }}

    # The kit's line for a /bin/bash that can't be started, a printf format
    # ending in its own newline.
    NO_BASH = {{ read_file("#{__DIR__}/../../../../vendor/ReleaseKit/scripts/update-forward-no-bash.txt") }} % "Conduit"

    # Exits with the helper's status.
    def update(words : Array(String)) : NoReturn
      hand_over(["update", "Conduit", program] + words)
    end

    # Runs the helper's doctor, then this program again as `ENTRY STATUS`, for
    # Conduit's own checks. With --json among WORDS, prints both as JSON.
    def doctor(entry : String, words : Array(String)) : NoReturn
      hand_over(["doctor", "--own-checks", entry, "Conduit", program] + words)
    end

    private def program : String
      Process.executable_path.not_nil!
    end

    private def hand_over(words : Array(String)) : NoReturn
      # Crystal ignores SIGPIPE, and an ignored signal stays ignored across exec.
      Signal::PIPE.reset
      Process.exec("/bin/bash", ["-c", SCRIPT, "releasekit-forward"] + words)
    rescue IO::Error # File::Error is one
      STDERR.print NO_BASH
      exit(CLI::FAILURE)
    end
  end
end

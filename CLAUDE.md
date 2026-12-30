# Conduit

A macOS menu-bar client for AWS Client VPN (`ConduitApp/`) and its companion
Crystal CLI (`tools/conduit-vpn/`). Both drive the AWS VPN Client's own
command-line interface as a subprocess.

## This repository is public

The code drives a VPN client, but it must never describe anyone's particular
VPN. Never commit — in source, comments, specs, fixtures, documentation,
configuration, or commit messages:

- Profile names. They arrive from the client at runtime.
- Endpoint addresses, routed ranges, or resolver addresses. Read them from the
  OS when they need to be displayed.
- Identity-provider names, single-sign-on endpoints, or account identifiers.
- Usernames, hostnames, or employer names.
- Home folder paths, or 1Password IDs. An example path is `/Users/<name>`.

Spec fixtures use invented profile names: `Alpha`, `Bravo`, `Charlie`, `Delta`.

Fixtures for the route and resolver parsers carry no addresses at all, not
even documentation ranges: the parsers locate fields without reading them, so
an opaque token exercises the same code.

Knowledge about one deployment stays outside this repository. Whatever
documents the deployment owns it; Conduit owns the mechanism.

`make audit` enforces this and runs as part of `make check`. It has two
layers: structural patterns in `scripts/check-disclosure.app.sh`, which
describe the *shape* of a leak and so catch cases nobody anticipated; and a
literal denylist kept deliberately outside the repository, since a committed
list of forbidden strings would be the disclosure it prevents. Point at it
with `CONDUIT_DENYLIST`, or leave it at `~/.conduit/denylist.txt`. It prints
only the file, line and kind of a match, never the text, and refuses (exit 2)
when a search fails: only "searched, nothing found" is clean.

**A listed word is taken out, and never added to any file in the repository.**
Only an `allowed:` line in the denylist itself excuses one. Allowing a value in
`scripts/check-disclosure.app.sh` is only for a false positive found by its
shape.

The audit reads every file git doesn't ignore, new ones included, as it is on
disk. It doesn't read commit messages or authors:
`scripts/check-disclosure.sh --commits HEAD --not origin/development` reads
those of a branch, with all that each commit adds.

Run `make hooks` once in each checkout: its hooks then read what is staged, each
commit's message, and every commit, branch and tag a push sends.

A leak that reaches a commit is not fixable by a follow-up commit — git keeps
the object. Run the audit before committing, not after.

On a fresh clone the denylist is absent and the audit refuses rather than
covering less than it claims. `SETUP.md` documents `RK_NO_PRIVATE_LIST=1` for
that case.

## Branches and releases

- Work lands on `development`. Feature branches
  (`kr/conduit-<feature>NN-<task>`) come off it, and land with
  `kr-cli git land`, run from the branch. It rebases first if `development`
  moved, looks through every commit for private details, runs the checks,
  fast-forwards `development` and pushes it. Never merge or push there by hand.
- `main` is the release branch and only ever fast-forwards to
  `development`. Never commit on `main`, not even a version bump.
- **No pull requests and no review loop** in this repository. That is a
  deliberate exception to the general git workflow; do not open PRs here.
- Kelly releases with `bin/release`; any agent may run it with `--dry-run` and
  show the description. It refuses an agent's real release without Kelly's word
  naming the app, or approval of that version's notes, relayed by the project's
  lead (see `bin/release --help`). **No other agent tags or publishes.**
  Release notes are public too: the audit covers them.
- Packaging, signing, releasing, installing and updating are
  [ReleaseKit](https://github.com/kellyredding/ReleaseKit)'s, vendored in
  `vendor/ReleaseKit/`, which is **never edited**: `make releasekit-check`
  refuses a file that differs. Conduit keeps its names and hooks alone:
  `releasekit.conf`, `install.app.sh`, `scripts/check-disclosure.app.sh`,
  `bin/lib/app.sh`, `bin/lib/signing-env.sh`, `bin/package` and `bin/release`.
- `install.sh` and `scripts/check-disclosure.sh` are assembled. Edit
  `install.app.sh` or `scripts/check-disclosure.app.sh`, then run
  `vendor/ReleaseKit/bin/assemble`.
- The version lives only in `VERSION`, repeated in `tools/conduit-vpn/shard.yml`
  by a bump; a spec keeps the two in step. The CLI reads it at compile time and
  `bin/package` stamps it into the app; never type a version anywhere else.
- The installed app is a signed copy at `~/Applications/Conduit.app`, put
  there by `install.sh`; `conduit-vpn update --local` installs a checkout.
  Never sign ad hoc for anything installed.
- Releases are signed with one self-signed identity (its certificate's common
  name is `Conduit Release Signing`) kept in 1Password, and pinned by its
  public certificate, `certificates/release.der`. Signing reads its
  account and item from `CONDUIT_SIGNING_OP_ACCOUNT` and
  `CONDUIT_SIGNING_OP_ITEM` (`op://VAULT/ITEM`), which a maintainer sets in
  their own shell profile. **Neither has a default, and none may be added**:
  the repository names no 1Password account, vault or item. Without them
  `bin/package` and `bin/release` (signing with op) and
  `bin/signing-identity` refuse with exit 2. Agents never run
  `bin/signing-identity create`; Kelly does.

## Building

```bash
make check         # CLI gate:  audit + lint + test + build + ReleaseKit's checks
make app-check     # app gate:  build + sandboxed smoke checks
make install-test  # install.sh, on an ad hoc package, in a throwaway home
make full-check    # all three
make dev           # fast unoptimized CLI binary at tools/conduit-vpn/build/
make build         # CLI + app
```

**`make check` does not cover the app.** It is the audit plus the CLI's gate,
and `make app-check` is separate — so a change touching both sides needs both
commands. Running only the first on a Swift change reports success having
compiled none of it.

Every `xcodebuild` starts behind `$(RK_CLEAN_ENV)`, since Xcode saves the
environment it is given, credentials included, in its build folder.

Crystal resolves through mise shims, so `crystal` and `shards` are called
directly. The version is pinned in `.tool-versions`.

`ConduitApp/project.yml` is the source of truth for the Xcode project, which
`xcodegen` regenerates on every build and which is not tracked. Never run
`xcodebuild` directly and never hand-edit the `.xcodeproj`.

**`ConduitApp/Models/` must stay Foundation-only.** The sandboxed `VPNSmoke`
check target compiles exactly that directory and nothing else, which is what
lets the model layer be exercised without a window server, a subprocess, or a
tunnel. Anything importing AppKit or SwiftUI belongs in `Services/` or
`Views/`; putting a parser there instead costs it every check in the suite.

`** BUILD SUCCEEDED **` proves nothing about whether the coding keys still match
what the client emits — that failure surfaces at runtime as an empty menu, which
is why the smoke target exists.

The smoke check covers decoding, settings resolution and writing, the
sensitivity rule, the menu-icon reduction, live versus abandoned transitions,
throughput differencing, and the route and resolver parsers. **It can't see
whether the client's output still has the shape the fixtures claim:** check
that against a real client.

Every path under `~/.conduit` has an environment override, so checks use
temporary folders and never touch it, except to read the denylist:
`CONDUIT_ROOT`, `CONDUIT_CONFIG`, `CONDUIT_CLIENT_HOME` and `CONDUIT_DENYLIST`.
`install.sh` goes by `HOME` instead, so its checks sandbox that. Outside the
folder, point `CONDUIT_CLIENT_PATH` (the vendor's client) and
`CONDUIT_DAEMON_LOG_DIR` (its daemon's logs) at stand-ins.

## Mirror contract

These pairs are one contract expressed in two languages. Changing one without
the other silently desynchronizes the CLI from the app:

| Crystal | Swift |
|---|---|
| `tools/conduit-vpn/src/conduit_vpn/paths.cr`  | `ConduitApp/ConduitApp/Models/Paths.swift`  |
| `tools/conduit-vpn/src/conduit_vpn/config.cr` | `ConduitApp/ConduitApp/Models/Config.swift` |
| `tools/conduit-vpn/src/conduit_vpn/models.cr` | `ConduitApp/ConduitApp/Models/VPNTypes.swift` |

Settings keys, their order and their defaults match exactly on both sides.
Never write a default back to the settings file: it would freeze today's
value.

## Facts about the client that shape the code

- **`connect` is asynchronous.** It reports that an attempt started and exits
  0 immediately. That is not success. Poll `get-connection-status` to a
  terminal state.
- **`NotConnected` is ambiguous** — it means both "idle" and "the attempt you
  just made failed". Disambiguate by whether progress was observed.
- **`disconnect` prints nothing on success.** The exit code is the only signal.
- **Errors arrive on stdout**, not stderr, as `{"status":"Error","message":…}`
  with exit 1.
- **`details` is not a signal of connectedness.** It is absent for an idle
  profile, but a stalled attempt returns it *present with every counter zero*.
  Keep it optional and never default the counters to zero: that exact payload
  arrives from the client, and a zeroed default is indistinguishable from it.
- **A stalled attempt blocks its own replacement.** After a wake the client
  starts an attempt nobody asked for, and if the network has not returned it
  parks in `WaitingForIdentity` for about ten minutes. Throughout, `connect`
  exits 1 with `Already connected to profile` while no tunnel exists at all —
  no route, no interface address, no bytes. `disconnect` clears it instantly
  and a `connect` then succeeds. Read the state, never the sentence.
- **Several connections can be live at once.** Not a single-valued state.
- **Conduit is never the only actor.** Connections are created and destroyed
  by other tools. Reconcile against the client continuously; never assume a
  state because Conduit asked for it.
- **Restarting or quitting the app never disconnects a tunnel.** The client's
  daemon owns them, and Conduit reconciles whatever it finds.
- Conduit registers no custom URL scheme.

## Do not

- Connect or disconnect a profile unless explicitly asked. Reading status is
  always fine.
- Talk to the client's daemon directly. It validates callers by code
  signature, so a third-party binary cannot connect.
- Health-check a connection by public IP. Tunnels are split, so an unchanged
  public IP is expected and proves nothing.

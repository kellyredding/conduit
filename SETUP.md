# Setup

To use Conduit, install a release (Apple Silicon, macOS 26 or later):

```bash
curl -fsSL https://raw.githubusercontent.com/kellyredding/conduit/main/install.sh | bash
conduit-vpn update    # later, to update both the CLI and the app
```

The rest of this file is building Conduit from source: the `conduit-vpn` command
line, the menu-bar app, or both. They are independent — the CLI is useful on
its own, and the app needs nothing from it at runtime.

## Prerequisites

- macOS 14 or later
- **AWS VPN Client 6.0 or later**, installed in `/Applications`. The command-line
  interface this drives first ships with 6.0; a 5.x install has no CLI at all,
  and Homebrew's cask tracked 5.x for a long time. Check with:
  `defaults read "/Applications/AWS VPN Client/AWS VPN Client.app/Contents/Info.plist" CFBundleShortVersionString`
- At least one VPN profile imported into the client. Conduit never provisions
  profiles — it reads whatever the client already knows about.
- **Crystal 1.18.2** (pinned in `.tool-versions`) and `shards`, for the CLI
- **Xcode** and **`xcodegen`**, for the app

## Clone

```bash
git clone https://github.com/kellyredding/conduit.git
cd conduit
```

## 1. Build and install the CLI

```bash
make cli-install
```

**Where things land:**

- `~/.conduit/bin/conduit-vpn` — the release binary
- `~/.local/bin/conduit-vpn` — a symlink to it, for `PATH`
- `~/.conduit/config.example.json` — every setting documented; never read back

Make sure `~/.local/bin` is on your `PATH`. This binary is unsigned and replaces
any installed release's, so `conduit-vpn doctor` reports it as changed until the
next `conduit-vpn update --force`. With no release installed there is no update
helper beside it, so `update` and `doctor` say to install Conduit first.

## 2. Build the app

```bash
make app-build     # or: make app-check, to build and run the smoke checks
open ConduitApp/build/Build/Products/Debug/Conduit.app
```

A development build runs from its build folder and is never installed. Each
build unregisters its product from Launch Services, so Spotlight and
`open -a Conduit` keep finding the installed copy in `~/Applications`.

Installing a checkout, `conduit-vpn update --local`, packages it with
`bin/package` and installs it with `install.sh --from`. Packaging signs with the
release identity (its certificate's common name is `Conduit Release Signing`),
which only the maintainer holds, and `install.sh` installs nothing signed
otherwise. `make install-test` checks packaging and installing without it: an
ad hoc package, installed in a throwaway home.

`ConduitApp/project.yml` is the source of truth for the Xcode project.
`xcodegen` regenerates it on every build and the `.xcodeproj` is not tracked, so
never edit it by hand and never call `xcodebuild` directly — the Makefile pins
`-derivedDataPath build` to keep output out of Xcode's global DerivedData, and
keeps your shell's credentials out of what Xcode saves there.

Conduit is a menu-bar accessory: no Dock icon, no window, no `⌘-Tab` entry. Look
for the bolt in the menu bar. It is deliberately **not** `LSUIElement`, because
that key would also hide it from Launch Services and make it impossible to find
after a rebuild; the app sets `.accessory` at launch instead.

## Packaging and releasing

`bin/package`, `bin/release`, `bin/signing-identity`, `install.sh` and
`conduit-vpn update` are
[ReleaseKit](https://github.com/kellyredding/ReleaseKit)'s, vendored in
`vendor/ReleaseKit/` and never edited there. Its README says how each works;
Conduit keeps only:

- `releasekit.conf` — installs and updates fetch with `curl`
- `install.app.sh` — the installer's names, the certificate every install is
  held to, and writing `config.example.json`. `install.sh` is assembled from
  it: run `vendor/ReleaseKit/bin/assemble` after an edit
- `bin/lib/app.sh` and `bin/lib/signing-env.sh` — the identifiers it signs as,
  and the names of the signing variables below
- `bin/package` — the two builds
- `bin/release` — the checks a release runs, and the client version its
  description asks for
- `scripts/check-disclosure.app.sh` — what the disclosure audit looks for, and
  where its list is. `scripts/check-disclosure.sh` is assembled from it, as
  `install.sh` is, and every release runs it

Signing with the release identity needs two variables naming where it lives in
1Password. Set them in your own shell profile; the repository names no
account, vault or item, so neither has a default:

```bash
export CONDUIT_SIGNING_OP_ACCOUNT='<account>.1password.com'   # sign-in address or account ID
export CONDUIT_SIGNING_OP_ITEM='op://<vault>/<item>'          # the identity's item
```

Without either, or with an item that is not `op://VAULT/ITEM`, `bin/package`,
`bin/release` and `bin/signing-identity` refuse (exit 2) before doing any work.
`--sign adhoc` needs neither.

## The disclosure audit, on a fresh clone

`make check` runs `make audit`, which **fails on a fresh clone** — by design, and
this is the one step that surprises people:

```
FAILED: there's no list of private words at ~/.conduit/denylist.txt, or named in $CONDUIT_DENYLIST. Its words were not looked for.
```

This repository is public and must never describe anyone's particular VPN. The
audit has two layers: structural patterns committed here in
`scripts/check-disclosure.app.sh`, which describe the *shape* of a leak; and a
list of literal terms that cannot live in the repository, since a committed list
of forbidden strings would be the disclosure it prevents.

That file is absent from any clone, so the audit refuses rather than quietly
covering less than it claims. Two ways forward:

```bash
# Accept the structural checks alone — right for most people
RK_NO_PRIVATE_LIST=1 make check

# Or supply your own list: one regular expression per line
#   $CONDUIT_DENYLIST, else ~/.conduit/denylist.txt
```

A line `allowed: TEXT` in that list excuses those very words. To check commits
before they are published (`scripts/check-disclosure.sh --commits`), it needs
one for their author, `allowed: Name <address>`.

`make hooks` turns on git hooks that run the same check at each commit and push.
They are optional unless you maintain Conduit. With no list,
`RK_NO_PRIVATE_LIST=1 git commit` lets a commit through on the structural checks
alone; a push is refused without one, so leave the hooks off if you push from
such a clone (`git config --unset core.hooksPath`).

If you keep the file in a synced directory, symlink the **file** into
`~/.conduit/` — never the directory itself. `~/.conduit/client-home` has to be
reachable without traversing a symlink or the vendor client refuses to start.

## Verify

```bash
conduit-vpn --version
conduit-vpn doctor    # the install, client binary, client home, addressing, profiles
conduit-vpn status    # every profile and its state
```

`doctor`'s checks of the client report counts and never profile names, and
they, like its checks of the install above them, print `~` for your home folder.

## Troubleshooting

### `Log directory ... failed security validation: Path is not canonical`

The vendor client refuses to start when its log directory is reached through a
symlink, and it derives that directory from `$HOME`. This is the reason Conduit
exists: it runs the client with a corrected `HOME`, at
`~/.conduit/client-home` by default.

Seeing this from Conduit means that directory has itself acquired a symlinked
parent. `conduit-vpn doctor` names the path. Move it with
`conduit-vpn config set client-home <path>`.

### `make check` fails with `there's no list of private words`

Expected on a clone — see the audit section above.

### `list-profiles` returns `[]`

Either no profile was ever imported, or a client upgrade dropped the
registrations. Conduit does not provision profiles; import them with the vendor
client (`import-profile`) and they will appear.

### A profile reports `"auth-type": "ad"` and asks for a password

Its configuration file is missing the `auth-federate` directive, so the client
classified the endpoint as Active Directory instead of detecting federated
sign-in. A config exported from client 5.x will not have it — 5.x recorded that
in its own metadata rather than in the file. Add the directive above
`auth-user-pass` and re-import.

### `connect` exits 1 with `Already connected to profile`, but nothing works

A stalled attempt holds the profile against replacement for roughly ten minutes
while no tunnel exists at all — no route, no interface address, no bytes. The
client says the same sentence whether the profile is genuinely connected or
merely held.

`disconnect` clears it instantly, and a `connect` then succeeds. Read the state,
never the sentence.

### Connected, routes installed, but nothing on the far side is reachable

Check the profile's configuration for `proto udp4`:

```bash
conduit-vpn get-config --profile-name <name> | grep '^proto'
```

A config that says only `proto udp` lets the endpoint resolve to whatever the
network offers. On a network that synthesizes addresses for IPv4-only
destinations, the client then builds a tunnel that carries nothing — it reports
itself connected, installs its routes, and no traffic passes. Nothing errors,
which is what makes it expensive to diagnose.

Naming the address family explicitly fixes it. Re-import after editing.

### Connections fail on one network and succeed on another

Likely the same address-synthesis problem. `conduit-vpn doctor` reports the
condition, and `conduit-vpn doctor --explain` describes the mechanism.

### Connected, but the tunnel seems to carry almost nothing

Probably correct. These tunnels are usually **split**: only specific
destinations route through them, so ordinary browsing never touches the tunnel
and its byte counters barely move. The public IP stays unchanged, which means an
unchanged public IP proves nothing either way.

Connection Details (`⌘D`) says which it is, read from the routing table rather
than assumed — including whether any tunnel carries the default route.

### `** BUILD SUCCEEDED **` but the app misbehaves

A successful compile proves nothing about whether the model layer still decodes
what the client emits: a file full of `Codable` types compiles whether or not
its coding keys match reality, and that failure surfaces at runtime as an empty
menu. Run `make app-check`, which builds and then runs the sandboxed smoke
target against fixtures.

### The app does not appear in Spotlight or `open -a Conduit`

`install.sh` registers `~/Applications/Conduit.app` and unregisters copies in
Xcode build folders, and `conduit-vpn doctor` names any other registered copy.
`conduit-vpn update --force` reinstalls and re-registers. To list what Launch
Services knows:

```bash
/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -dump | grep -i "path.*Conduit.app"
```

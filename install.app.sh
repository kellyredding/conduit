# shellcheck shell=bash
# shellcheck disable=SC2034 # read by ReleaseKit's install-core.sh and cores
# Conduit's names and hooks for ReleaseKit's installer: vendor/ReleaseKit/bin/assemble
# writes install.sh from this file and install-core.sh. ReleaseKit's cores read
# the names it shares from here too, so the packaging and the release agree.
#
# An install never touches the settings (~/.conduit/config.json), the client
# home or the denylist.

RK_TOOL="conduit-vpn"
RK_DISPLAY_NAME="Conduit"
RK_REPO="kellyredding/conduit"
RK_ASSET="conduit-darwin-arm64.tar.gz"
RK_ROOT_DIR="$HOME/.conduit"
RK_MIN_MACOS=26
RK_ARCHS="arm64"
RK_HELPERS="releasekit-update"
RK_LAUNCH_SERVICES=true
RK_CERTIFICATE="certificates/release.der"
RK_IDENTITY="Conduit Release Signing"
# The CLI and the app read their root from CONDUIT_ROOT, which the specs point
# at a sandbox.
RK_ROOT_VAR="CONDUIT_ROOT"

# Documents every setting and is never read back, so it is written again to
# match the defaults of the binary just installed.
# shellcheck disable=SC2329 # ReleaseKit's hook, called by install-core.sh
rk_before_record() {
  local example="$RK_ROOT_DIR/config.example.json"
  "$RK_ROOT_DIR/bin/conduit-vpn" config example </dev/null >"$example.new"
  mv -f "$example.new" "$example"
  rk_step "Wrote $example"
}

# shellcheck disable=SC2329 # ReleaseKit's hook, called by install-core.sh
rk_next_step() {
  $RK_FIRST_INSTALL || return 0
  rk_say "Conduit lives in the menu bar, and asks to post notifications the first time it opens."
}

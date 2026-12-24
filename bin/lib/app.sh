# shellcheck shell=bash
# shellcheck disable=SC2034 # read by ReleaseKit's cores, sourced after this
# Conduit's names for ReleaseKit's cores (vendor/ReleaseKit/scripts) beyond
# those install.app.sh shares with them, with its signing settings. Sourced by
# bin/package, bin/release and bin/signing-identity; each defines its own hooks.

# The CLI is signed as com.kellyredding.conduit-vpn and the app as
# com.kellyredding.Conduit, which macOS ties its notification permission and
# login item to.
RK_BINARY_ID_PREFIX="com.kellyredding"
# What conduit-vpn update's help says an update replaces.
RK_UPDATE_INSTALLS=$'Updates ~/.conduit/bin and ~/Applications/Conduit.app, and never settings. An\nopen Conduit runs the old build until you quit and reopen it.'

# shellcheck source-path=SCRIPTDIR source=signing-env.sh
. "$(dirname "${BASH_SOURCE[0]}")/signing-env.sh"

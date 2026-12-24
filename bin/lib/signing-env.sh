# shellcheck shell=bash
# Conduit's signing settings for ReleaseKit's cores (vendor/ReleaseKit): where
# the release identity lives in 1Password, and the names signing goes by. The
# pin is the certificate install.app.sh names. Sourced by bin/lib/app.sh. Two
# variables name the identity, set in the maintainer's own shell profile,
# never in this repository, and neither has a default:
#
#   CONDUIT_SIGNING_OP_ACCOUNT  the 1Password account holding the identity: its
#                               sign-in address or account ID (op --account)
#   CONDUIT_SIGNING_OP_ITEM     the identity's item, op://VAULT/ITEM, as
#                               bin/signing-identity create stores it
#
# A signer with a key source exports RK_KEY_SOURCE_PATH in their own profile;
# Conduit names none.

# shellcheck disable=SC2034 # read by ReleaseKit's signing-env.sh and sign.sh
{
  RK_SIGNING_OP_ACCOUNT_VAR=CONDUIT_SIGNING_OP_ACCOUNT
  RK_SIGNING_OP_ITEM_VAR=CONDUIT_SIGNING_OP_ITEM
  # The signing's name, as a key source knows it.
  RK_SIGNING_NAME="conduit-macos-release"
  # What the 1Password prompt and a key source's approval call it.
  RK_SIGNING_LABEL="Conduit.app"
  RK_SIGNING_PROGRESS_LABEL="Conduit.app and conduit-vpn"
}

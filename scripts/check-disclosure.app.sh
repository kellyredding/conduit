# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034 # patterns, and a name disclosure-core.sh reads
# This repository is public. The code drives a VPN client, but it must never
# describe anyone's particular VPN: no endpoint, routed range, resolver, account
# identifier, profile name, identity provider or employer. The rules below know
# the shape of such a leak, so they can stand here. The words that must never
# appear are on a list outside the repository: committed, it would be the leak.

RK_PRIVATE_LISTS=("denylisted term|CONDUIT_DENYLIST|~/.conduit/denylist.txt|patterns|any-case")

rk_disclosure_kinds() {
  rk_disclosure_addresses "network address literal" '0\.0\.0\.0' '127\.0\.0\.1' '255\.255\.255\.255'
  rk_disclosure_kind "routed range (CIDR)" "" '\b[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}\b'
  rk_disclosure_emails "email address"
  rk_disclosure_kind "cloud account identifier" "" '\b[0-9]{12}\b'
  rk_disclosure_kind "cloud resource name" "" 'arn:[a-z-]*:'
  rk_disclosure_kind "internal hostname" "" '\.(internal|corp|intranet)\b'
  # Where the signing key lives is the maintainer's own business. A placeholder
  # vault is all capitals, <anything>, Example..., the start of a regular
  # expression, or a variable, by exact name, that ReleaseKit's scripts fill.
  rk_disclosure_references "1Password reference to a vault that is not a placeholder" \
    '[A-Z]+' '<[^>]*>' '…' 'Example[^/]*' '[\[(].*' '[$](rkkn_vault_id|rkkn_vault_name|rksi_vault)'
  # A sign-in address names an account, even the common one that starts with my.
  rk_disclosure_kind "1Password account address that is not a placeholder" "" \
    '(<[^>[:space:]]*>|[a-z0-9][a-z0-9_-]*)\.1password\.(com|eu|ca)' \
    '(?i)(example|<[^>]*>)\.1password\.(com|eu|ca)'
  # The shape of a 1Password ID. The last two allowed are pieces of the base64
  # program in ReleaseKit's forwarder test.
  rk_disclosure_kind "26-character ID" "" '\b[a-z0-9]{26}\b' \
    '[A-Za-z]+' '[a]gIqPP72ciiDIufa8k2Vtaklxs' '[3]5ps3VFspWUdm8P1VtdHx7JFe0'
  rk_disclosure_homes "home folder" 'me' 'you' 'someone' 'Shared'
  # ReleaseKit's rule takes /Users only in that case, and macOS takes any.
  rk_disclosure_kind "home folder" "" '/[U]sers/[^/\s"'"'"'`)]+' '/[U]sers/(me|you|someone|Shared|<[^>]*>)'
}

rk_disclosure_advice() {
  cat <<'EOF'

This repository is public. Environment details belong at runtime, not in
source: profile names come from the client, routes and resolvers from the OS.

A listed word: take it out, and never add it to any file in this repository.
Only an "allowed:" line in the private list itself excuses one.

A false positive found by its shape, never a listed word: allow that value
alone in scripts/check-disclosure.app.sh, run vendor/ReleaseKit/bin/assemble,
and say in the commit why it is safe.
EOF
}

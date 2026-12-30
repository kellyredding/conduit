#!/usr/bin/env bash
#
# check-disclosure.sh — refuse to ship deployment-specific details.
#
# This repository is public. The code drives a VPN client, but it must never
# describe anyone's particular VPN: no endpoint addresses, no routed ranges,
# no resolver addresses, no account identifiers, no profile names, no
# identity-provider names, no employer names. Everything environment-specific
# is runtime data, read from the client or from the OS.
#
# Two layers, because they fail differently:
#
#   1. STRUCTURAL patterns, defined here. These describe the *shape* of a
#      leak — a dotted quad, a CIDR block, an account identifier — so they
#      catch new leaks nobody thought to add to a list, and they can live in
#      a public repository because they name nothing.
#
#   2. A LITERAL denylist, deliberately NOT in this repository. It holds the
#      exact strings that must never appear here, which is precisely why
#      committing it would be the leak it exists to prevent. It is optional:
#      absent means the structural layer runs alone.
#
#        $CONDUIT_DENYLIST, else ~/.conduit/denylist.txt, else ./denylist.txt
#
#      One extended-regex pattern per line; blank lines and #-comments are
#      ignored. Matching is case-insensitive.
#
# A finding prints only the file, the line and the kind of match, never the
# text: printed here, it would land in a log or an agent's transcript.
#
# Scans git-tracked files only, so build output and scratch files are out of
# scope. Exit 1 on any match, 2 on bad usage or a search that failed: only
# "searched, nothing found" is clean.
#
#   scripts/check-disclosure.sh --file PATH...
#
# scans those files instead, tracked or not: bin/release checks the release
# description it generates this way, since that text is published too.

set -euo pipefail

# Says why nothing was proved. Never quote an argument, a pattern or a path from
# the environment here: any of them can hold the thing being kept out.
cn_refuse() { echo "check-disclosure.sh: $1" >&2; exit 2; }

files=()
if [ "${1:-}" = "--file" ]; then
  shift
  [ "$#" -gt 0 ] || cn_refuse "--file needs at least one path"
  for path in "$@"; do
    [ -f "$path" ] || cn_refuse "--file path $((${#files[@]} + 1)) is not a file"
    files+=("$(cd "$(dirname "$path")" && pwd)/$(basename "$path")")
  done
elif [ "$#" -gt 0 ]; then
  cn_refuse "usage: scripts/check-disclosure.sh [--file PATH...]"
fi
command -v rg >/dev/null || cn_refuse "ripgrep (rg) is not installed"

cd "$(git rev-parse --show-toplevel)"

SELF="scripts/check-disclosure.sh"
found=0

cn_scanned_files() {
  if [ "${#files[@]}" -gt 0 ]; then
    printf '%s\0' "${files[@]}"
  else
    git ls-files -z
  fi
}

cn_search_failed() {
  cn_refuse "the search for \"$1\" failed, so nothing is proved clean. Is a tracked file missing or unreadable, or a denylist pattern invalid?"
}

# Every match as PATH, LINE and TEXT with \x1f between, ignoring case. rg exits
# 1 for no match and higher for a failure, which xargs would blur, so only a
# failure is passed on. rg's own message is dropped: it can quote a pattern.
cn_matches() {
  cn_scanned_files | xargs -0 sh -c 'rg "$@" || [ "$?" -eq 1 ]' sh \
    --no-config --no-heading --with-filename --line-number --color never \
    --field-match-separator '\x1f' --ignore-case "$@" -- 2>/dev/null
}

# rg over stdin, where no line left is a fine result and a failure is not.
cn_filter() { rg --no-config --color never "$@" - 2>/dev/null || [ "$?" -eq 1 ]; }

# cn_matches lines down to PATH:LINE, once each.
cn_locations() {
  LC_ALL=C awk -F '\037' 'NF > 1 { print $1 ":" $2; next } NF' | LC_ALL=C sort -u
}

# Non-fatal individually, so a single run surfaces every problem rather than
# only the first.
cn_report() {
  local label="$1" hits="$2"
  [ -z "$hits" ] && return 0
  found=1
  printf '\n  %s\n' "$label"
  printf '%s\n' "$hits" | sed 's/^/    /'
}

# scan_each LABEL PATTERN [ALLOW...]
#
# Each match is judged alone, so an allowed value cannot hide a real one on the
# same line: an allowance must match the whole matched text (case-sensitive
# unless it starts with (?i)).
scan_each() {
  local label="$1" pattern="$2" hits allow
  shift 2

  hits=$(cn_matches --only-matching --regexp "$pattern" | cn_filter -v "^$SELF\x1f") \
    || cn_search_failed "$label"
  for allow in "$@"; do
    hits=$(printf '%s\n' "$hits" | cn_filter -v "^[^\x1f]*\x1f[0-9]+\x1f(?:${allow})\$") \
      || cn_search_failed "$label"
  done
  hits=$(printf '%s\n' "$hits" | cn_locations) || cn_search_failed "$label"
  cn_report "$label" "$hits"
}

if [ "${#files[@]}" -gt 0 ]; then
  echo "disclosure audit: ${#files[@]} file(s)"
else
  echo "disclosure audit"
fi

# A dotted quad is almost never legitimate in source here. Loopback, the
# unspecified address, and the broadcast address are the exceptions.
scan_each "network address literal" \
  '\b[0-9]{1,3}(\.[0-9]{1,3}){3}\b' \
  '0\.0\.0\.0' '127\.0\.0\.1' '255\.255\.255\.255'

scan_each "routed range (CIDR)" \
  '\b[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}\b'

# Every commit carries its author's address, so that one is allowed. It is kept
# as the SHA-256 of its lower-case form: written out, this would be one more
# copy of it, and read from another file, whatever that file held would pass.
# Any other is a finding, on the same line or the same domain too.
AUTHOR_SHA256="829655648cad429097e3e261156537687a21f37167be725befcc5c5b4ce0f1e0"
email='[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}'
addresses=$(cn_matches --only-matching --regexp "$email" \
  | LC_ALL=C awk -F '\037' '{ print tolower($3) }' | LC_ALL=C sort -u) \
  || cn_search_failed "email address"
author=""
while IFS= read -r address; do
  [ -n "$address" ] || continue
  digest=$(printf '%s' "$address" | shasum -a 256 2>/dev/null) \
    || cn_refuse "could not take the digest of an email address (is shasum installed?)"
  if [ "${digest%% *}" = "$AUTHOR_SHA256" ]; then author="$address"; fi
done <<< "$addresses"
author="${author//./[.]}"
scan_each "email address" "$email" ${author:+"(?i)${author//+/[+]}"}

scan_each "cloud account identifier" '\b[0-9]{12}\b'
scan_each "cloud resource name"      'arn:[a-z-]*:'
scan_each "internal hostname"        '\.(internal|corp|intranet)\b'

# Where the signing key lives is the maintainer's own business. The match stops
# at the vault; a placeholder vault is all capitals, <anything>, Example...,
# the start of a regular expression (the signing scripts' own checks), or one of
# three variables, by exact name, that ReleaseKit's scripts fill as they run.
scan_each "1Password reference to a vault that is not a placeholder" \
  'op://([^/\s"'"'"'`)\]},][^/"'"'"'`)\]},]*)?' \
  'op://([A-Z]+|<[^>]*>|…|Example[^/]*|[\[(].*|[$](rkkn_vault_id|rkkn_vault_name|rksi_vault))?'

# A sign-in address names an account, even the common one that starts with my.
scan_each "1Password account address that is not a placeholder" \
  '(<[^>[:space:]]*>|[a-z0-9][a-z0-9_-]*)\.1password\.(com|eu|ca)' \
  '(?i)(example|<[^>]*>)\.1password\.(com|eu|ca)'

# Layer 2: the literal list, kept outside the repository.
DENYLIST="${CONDUIT_DENYLIST:-}"
shown="\$CONDUIT_DENYLIST"
if [ -z "$DENYLIST" ]; then
  if [ -f "$HOME/.conduit/denylist.txt" ]; then
    DENYLIST="$HOME/.conduit/denylist.txt"
    shown=\~/.conduit/denylist.txt
  elif [ -f "denylist.txt" ]; then
    DENYLIST="denylist.txt"
    shown="./denylist.txt"
  fi
fi

# `rg --file` takes every line as a pattern — it has no notion of comments,
# and a blank line is a pattern matching everything. Strip both before
# handing the file over, or the denylist reports the entire repository.
compiled=$(mktemp)
trap 'rm -f "${compiled:?}"' EXIT
if [ -n "$DENYLIST" ] && [ -f "$DENYLIST" ]; then
  [ -r "$DENYLIST" ] || cn_refuse "could not read the denylist, $shown"
  cn_filter -v '^[[:space:]]*(#|$)' < "$DENYLIST" > "$compiled" \
    || cn_refuse "could not read the denylist, $shown"
fi

if [ -s "$compiled" ]; then
  hits=$(cn_matches --file "$compiled" | cn_filter -v "^$SELF\x1f" | cn_locations) \
    || cn_search_failed "denylisted term"
  cn_report "denylisted term" "$hits"
  echo "  denylist: $shown"
else
  # Refusing here rather than warning. A guard that quietly covers less than
  # it claims is worse than no guard: the structural layer alone would still
  # print "clean" and let the commit through, so a machine that was never set
  # up would silently lose the literal layer with no signal at all.
  cat <<'EOF'

FAILED — no literal denylist found.

The structural checks ran, but the terms that must never appear verbatim live
outside this repository and none was located, or the list found has no terms.
Looked for, in order:
  $CONDUIT_DENYLIST, ~/.conduit/denylist.txt, ./denylist.txt

On a configured machine the file is a symlink into the sync tree. To restore:
  mkdir -p ~/.conduit
  ln -s ~/Sync/<user>/conduit/denylist.txt ~/.conduit/denylist.txt

Symlink the file, never ~/.conduit itself — the client home beneath it has to
be reachable without traversing a symlink.

Working on a clone with no such list, and accepting structural checks alone:
  CONDUIT_ALLOW_NO_DENYLIST=1 make check
EOF
  [ "${CONDUIT_ALLOW_NO_DENYLIST:-}" = "1" ] || exit 1
  echo
  echo "  denylist: none — proceeding on CONDUIT_ALLOW_NO_DENYLIST"
fi

if [ "$found" -ne 0 ]; then
  cat <<'EOF'

FAILED — the matches above look deployment-specific.

This repository is public. Environment details belong at runtime, not in
source: profile names come from the client, routes and resolvers from the OS.
If a match is a false positive, add a narrow allowance in scripts/check-disclosure.sh
and say in the commit why it is safe.
EOF
  exit 1
fi

echo "  clean"

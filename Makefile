.PHONY: all audit hooks check build dev test lint format clean wiring-check \
        cli-build cli-check cli-dev cli-test cli-lint cli-format cli-install cli-clean \
        app-build app-smoke app-check app-release app-clean

# ReleaseKit's test marker, for every target: an install a test reaches goes
# only into a sandboxed HOME, or is refused.
export RK_SANDBOX := 1

all: cli-build

# releasekit-check, install-test, forwarder-test and full-check, as in every app.
include vendor/ReleaseKit/releasekit.mk
RK_INSTALL_TEST_ARGS = --expect .conduit/bin/conduit-vpn --expect .conduit/config.example.json \
  --expect .conduit/installed-manifest.json --expect Applications/Conduit.app \
  --version-cmd .local/bin/conduit-vpn --helper .conduit/bin/releasekit-update \
  --keep .conduit/config.json --keep .conduit/denylist.txt --keep .conduit/client-home/client.log
RK_FORWARDER_TEST_ARGS = --app Conduit --doctor tools/conduit-vpn/build/conduit-vpn
# make check writes under tools/ and make app-check under ConduitApp/, so they
# run side by side.
RK_FULL_CHECK_UNIT = check
RK_FULL_CHECK_APP = app-check
RK_FULL_CHECK_INSTALL = install-test
# Set outside, each has a gate check less than it says, or something else: the
# CLI's build folder, one slice of its specs, and what the app's builds are
# given. Not the audit's denylist: a release runs the audit itself, by its own.
RK_GATE_VARIABLES = BUILDDIR SPEC_SPLIT RK_CLEAN_KEEP

# ReleaseKit's wiring check: bin/package and bin/release source this copy's
# cores and Conduit's settings, name no key or approval source of Conduit's
# own, and take one from RK_KEY_SOURCE_PATH; a release is approved by
# Conduit's names alone.
wiring-check:
	env -u RK_KEY_SOURCE_PATH -u RK_APPROVAL_SOURCE_PATH vendor/ReleaseKit/scripts/wiring-check --sandbox \
	    --key-source none --approval-source none --names "Conduit, conduit-vpn" --other-apps "" \
	    --approves "release Conduit" --refuses "release it now"
	env -u RK_APPROVAL_SOURCE_PATH RK_KEY_SOURCE_PATH=/nonexistent/key-source.sh \
	    vendor/ReleaseKit/scripts/wiring-check --sandbox --key-source missing

# --- Disclosure audit ---

# Refuses deployment-specific details in every file git doesn't ignore. Part of
# `check` rather than an optional extra: a leak cannot be undone by a later
# commit, so the only useful time to catch one is before it is committed.
audit:
	./scripts/check-disclosure.sh

# Turns on the hooks in .githooks/, which run the audit at each commit and push.
# Once per checkout.
hooks:
	git config core.hooksPath .githooks

# --- Crystal CLI ---

cli-build:   ; $(MAKE) -C tools/conduit-vpn build
cli-check:   ; $(MAKE) -C tools/conduit-vpn check
cli-dev:     ; $(MAKE) -C tools/conduit-vpn dev
cli-test:    ; $(MAKE) -C tools/conduit-vpn test
cli-lint:    ; $(MAKE) -C tools/conduit-vpn lint
cli-format:  ; $(MAKE) -C tools/conduit-vpn format
# The CLI alone, unsigned, for iterating on it. The app is installed only by
# install.sh (`conduit-vpn update --local` for a checkout).
cli-install: ; $(MAKE) -C tools/conduit-vpn install
cli-clean:   ; $(MAKE) -C tools/conduit-vpn clean

# --- Swift app ---

app-build:     ; $(MAKE) -C ConduitApp build
app-smoke:     ; $(MAKE) -C ConduitApp smoke
app-release:   ; $(MAKE) -C ConduitApp release
app-clean:     ; $(MAKE) -C ConduitApp clean

# A release gate: run on a clean tree, its last line records it for a release
# of that tree.
app-check:
	$(MAKE) -C ConduitApp check
	@$(RK_GATE_PASSED)

# --- Aggregates ---

build:   cli-build app-build
clean:   cli-clean app-clean

# Delegates rather than restating the CLI's own gate. Spelling the steps out
# here once meant they drifted: this ran the specs and only then rebuilt the
# binary they exercise, so every run tested the previous build. A suite that
# reports on code that is no longer there is worse than no suite. The forwarder
# test runs the binary cli-check just built. A release gate, as app-check is.
check: audit
	$(MAKE) cli-check
	@$(RK_MK_DIR)/bin/side-by-side releasekit-check wiring-check forwarder-test
	@$(RK_GATE_PASSED) cli-check releasekit-check wiring-check forwarder-test
dev:    cli-dev
test:   cli-test
lint:   cli-lint
format: cli-format

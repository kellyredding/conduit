.PHONY: build install clean test lint format check dev dev-binary

# A cache per checkout, so two spec runs at once can't swap spec programs.
export CRYSTAL_CACHE_DIR ?= $(CURDIR)/build/crystal-cache

PREFIX   ?= $(HOME)/.conduit
BINDIR   ?= $(PREFIX)/bin
LINKDIR  ?= $(HOME)/.local/bin
BUILDDIR ?= build

SPEC_PROCESSES ?= 4

# The specs as several processes side by side, through ReleaseKit's runner. The
# integration specs exercise the built binary as a subprocess, so it is built
# first, beside the specs' own build. One file alone: `make dev`, then
# `crystal spec spec/integration/doctor_spec.cr`.
test:
	../../vendor/ReleaseKit/bin/spec-split --processes $(SPEC_PROCESSES) --beside dev-binary --tmpdir /tmp

lint:
	crystal tool format --check src spec

format:
	crystal tool format src spec

# Recipe lines, since formatting under a build would change what it reads.
check:
	$(MAKE) format
	$(MAKE) test
	$(MAKE) lint

dev: format
	$(MAKE) dev-binary

dev-binary:
	@mkdir -p $(BUILDDIR)
	crystal build -o $(BUILDDIR)/conduit-vpn src/conduit_vpn.cr

build:
	@mkdir -p $(BUILDDIR)
	shards install
	crystal build --release --no-debug -o $(BUILDDIR)/conduit-vpn src/conduit_vpn.cr

# Two compilations on purpose. `check` validates behavior against the dev
# binary; `build` produces the optimized artifact that gets installed.
# Collapsing them would ship a binary no spec ever ran against.
#
# ReleaseKit's guard comes first, refusing an agent an install over the live
# one, and check and build are recipe lines after it, never prerequisites,
# which make -j would start beside it.
install:
	@../../vendor/ReleaseKit/scripts/install-guard --live '~/.conduit' conduit-vpn "$(PREFIX)" "$(BINDIR)" "$(LINKDIR)"
	$(MAKE) check
	$(MAKE) build
	install -d $(BINDIR) $(LINKDIR)
	install -m 755 $(BUILDDIR)/conduit-vpn $(BINDIR)/.conduit-vpn.new
	mv -f $(BINDIR)/.conduit-vpn.new $(BINDIR)/conduit-vpn
	ln -sfn $(BINDIR)/conduit-vpn $(LINKDIR)/conduit-vpn
	@# Documents every setting, and is never read back. Regenerated on each
	@# install so it tracks the defaults in the binary beside it, rather than
	@# the ones that happened to ship the first time it was written.
	$(BINDIR)/conduit-vpn config example > $(PREFIX)/config.example.json
	@echo "installed $(BINDIR)/conduit-vpn"
	@echo "linked    $(LINKDIR)/conduit-vpn"
	@echo "wrote     $(PREFIX)/config.example.json"

clean:
	rm -rf $(BUILDDIR) lib .shards

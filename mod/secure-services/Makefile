# Secure Services build targets for the ODP QEMU SBSA Platform.
#
# SPDX-License-Identifier: MIT
#

QEMU_RUST_BIN := Build/qemu-ec-sp.bin
QEMU_RUST_DTS := Build/qemu-ec-sp.dts
EC_SECURE_DTS := platform/linker/qemu-ec-sp.dts

include ../../Common.mk

# Optional cargo features (e.g. test-bypass-locality-check for e2e tests)
CARGO_FEATURES ?=
# Cargo profile to build with (release or coverage)
CARGO_PROFILE ?= release

# ------------------------------------------------------------
# Source + build-config tracking for incremental rebuilds
# ------------------------------------------------------------
# Without this the binary rule depended on the phony `builder-image` target and
# so re-ran cargo (and the downstream UEFI/stuart build) on *every* `make
# run_all`, even when nothing had changed. We track the actual Rust sources of
# the platform crate and its path-dependency crates in the odp-secure-services
# submodule, and `builder-image` is now an order-only prerequisite (below) so
# it no longer forces a rebuild.
#
# A marker file records the cargo feature/profile combo of the last build. We
# compare it to the requested combo at parse time and, when it differs, add an
# unconditional (phony) prerequisite so switching between the default and the
# test-bypass/coverage builds (e2e-test) still forces a rebuild even when no
# source file changed.
SS_SUBMODULE_MANIFEST := odp-secure-services/rust-toolchain.toml
SS_SOURCES := $(if $(wildcard $(SS_SUBMODULE_MANIFEST)),\
	$(shell find platform odp-secure-services -type f \
		\( -name '*.rs' -o -name 'Cargo.toml' -o -name 'Cargo.lock' \
		   -o -name 'build.rs' -o -name '*.x' -o -name '*.ld' -o -name '*.dts' \) \
		-not -path '*/target/*' 2>/dev/null))
SS_BUILD_CONFIG := Build/.build-config
SS_CONFIG_VALUE := $(CARGO_PROFILE) $(CARGO_FEATURES)
SS_PREV_CONFIG := $(if $(wildcard $(SS_BUILD_CONFIG)),$(shell cat $(SS_BUILD_CONFIG) 2>/dev/null))
ifneq ($(strip $(SS_CONFIG_VALUE)),$(strip $(SS_PREV_CONFIG)))
SS_CONFIG_FORCE := force-rebuild
endif

all: $(QEMU_RUST_BIN) $(QEMU_RUST_DTS)

.PHONY: force-rebuild
force-rebuild:

# ------------------------------------------------------------
# Build Secure EC Service
# ------------------------------------------------------------
$(QEMU_RUST_BIN): $(QEMU_RUST_DTS) $(SS_SOURCES) $(SS_CONFIG_FORCE) | builder-image
	$(call GROUP,Build Secure EC Service)
	@mkdir -p Build
	@$(DC_RUN) -w mod/secure-services/platform -- \
		cargo objcopy --target=aarch64-unknown-none --profile $(CARGO_PROFILE) $(if $(CARGO_FEATURES),--features=$(CARGO_FEATURES),) -- -O binary ../$(QEMU_RUST_BIN)
	@printf '%s\n' '$(strip $(SS_CONFIG_VALUE))' > $(SS_BUILD_CONFIG)
	$(call ENDGROUP)
	@touch $@
	@touch $@

# ------------------------------------------------------------
# Copy DTS file to build directory
# ------------------------------------------------------------
$(QEMU_RUST_DTS): $(EC_SECURE_DTS)
	mkdir -p Build
	cp $(EC_SECURE_DTS) $(QEMU_RUST_DTS)

clean:
	rm -rf Build
	@$(DC_RUN) -w mod/secure-services/platform -- cargo clean

.PHONY: all clean force-rebuild

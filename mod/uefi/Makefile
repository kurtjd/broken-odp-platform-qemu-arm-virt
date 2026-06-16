# UEFI firmware build targets for the ODP QEMU SBSA Platform.
#
# SPDX-License-Identifier: MIT
#


include ../../Common.mk

STUART_PLATFORM_BUILD := Platforms/QemuArmVirtPkg/PlatformBuild.py
STUART_WORKDIR := mod/uefi/patina-qemu
FEATURE_OVERLAY_HOST := $(REPO_ROOT_IN_HOST)/mod/uefi/.stuart-overlay
FEATURE_OVERLAY_DC := $(REPO_ROOT_IN_DEVCONTAINER)/mod/uefi/.stuart-overlay
PATINA_FEATURE_BASE_DC := $(REPO_ROOT_IN_DEVCONTAINER)/mod/uefi/patina-qemu/Platforms/QemuArmVirtPkg
FEATURE_SOURCE_DC := $(REPO_ROOT_IN_DEVCONTAINER)/mod/uefi/platform/QemuArmVirtPkg
SECURE_SERVICES_BUILD_DC := $(REPO_ROOT_IN_DEVCONTAINER)/mod/secure-services/Build

# QEMU wrapper that injects the EC co-simulation chardev sockets without
# patching the patina-qemu submodule's QemuRunner plugin. Passed to stuart as
# the QEMU_PATH build var; the real qemu binary is forwarded via REAL_QEMU.
QEMU_EC_WRAPPER_DC := $(REPO_ROOT_IN_DEVCONTAINER)/scripts/qemu-ec-wrapper.sh

define PREPARE_FEATURE_OVERLAY
	@$(DC_RUN) -- rm -rf $(FEATURE_OVERLAY_DC)
	@$(DC_RUN) -- mkdir -p $(FEATURE_OVERLAY_DC)/QemuArmVirtPkg
	@$(DC_RUN) -- rsync -a $(PATINA_FEATURE_BASE_DC)/ $(FEATURE_OVERLAY_DC)/QemuArmVirtPkg/
	@$(DC_RUN) -- rsync -a $(FEATURE_SOURCE_DC)/ $(FEATURE_OVERLAY_DC)/QemuArmVirtPkg/
endef

# TPM is enabled for the QEMU ARM VIRT build by default. Callers can
# override TPM_DEV at invocation time, e.g. `make run TPM_DEV=/tmp/swtpm.sock`.
TPM_DEV ?= /tmp/mytpm1/swtpm-sock

# Unix sockets used to connect QEMU's virtual I2C controller and PL061 GPIO
# to an external embedded controller (EC) QEMU instance. The EC side creates
# the socket servers; this QEMU connects to them as a client (server=off).
# Set to empty to disable (e.g. `make run EC_I2C_SOCK= EC_GPIO_SOCK=`).
EC_I2C_SOCK ?= /tmp/qemu-ec-i2c.sock
EC_GPIO_SOCK ?= /tmp/qemu-ec-gpio.sock

# ------------------------------------------------------------
# Incremental-build tracking for the EC UEFI build
# ------------------------------------------------------------
# `patina-qemu-ec` used to be a plain phony target, so `make run_all` re-ran the
# full stuart setup/update/build every time even when nothing had changed —
# unlike `make run`, which just re-flashes the existing firmware. We now gate
# the build behind a stamp file that depends on the real inputs: the
# secure-services SP binary/DTS, the platform feature-overlay sources, and the
# patina-qemu submodule's checked-out commit (via .git/modules HEAD). The stamp
# is removed by `clean` so a clean always forces a rebuild.
UEFI_EC_STAMP := $(REPO_ROOT_IN_HOST)/mod/uefi/.patina-qemu-ec.stamp
SECURE_SERVICES_BIN_HOST := $(REPO_ROOT_IN_HOST)/mod/secure-services/Build/qemu-ec-sp.bin
SECURE_SERVICES_DTS_HOST := $(REPO_ROOT_IN_HOST)/mod/secure-services/Build/qemu-ec-sp.dts
UEFI_PLATFORM_SRC := $(REPO_ROOT_IN_HOST)/mod/uefi/platform
PATINA_QEMU_HEAD := $(REPO_ROOT_IN_HOST)/.git/modules/patina-qemu/HEAD
UEFI_EC_DEPS := $(SECURE_SERVICES_BIN_HOST) $(SECURE_SERVICES_DTS_HOST) \
	$(shell find $(UEFI_PLATFORM_SRC) -type f 2>/dev/null) \
	$(wildcard $(PATINA_QEMU_HEAD))

all: patina-qemu-ec

# ------------------------------------------------------------
# Build UEFI without EC Support
# ------------------------------------------------------------
patina-qemu: builder-image
	$(call GROUP,Build UEFI (no EC))
	$(PREPARE_FEATURE_OVERLAY)
	@$(DC_RUN) -w $(STUART_WORKDIR) -- stuart_setup -c $(STUART_PLATFORM_BUILD) FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)
	@$(DC_RUN) -w $(STUART_WORKDIR) -- stuart_update -c $(STUART_PLATFORM_BUILD) FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)
	@$(DC_RUN) -w $(STUART_WORKDIR) -- stuart_build -c $(STUART_PLATFORM_BUILD) FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)
	$(call ENDGROUP)

# ------------------------------------------------------------
# Build UEFI with EC Support
# ------------------------------------------------------------
# REPO_ROOT_IN_DEVCONTAINER is referenced for stuart args (paths must be
# valid inside the container where stuart actually runs).
#
# Phony alias so callers keep saying `make patina-qemu-ec`; the real work lives
# on the stamp rule, which only fires when one of its inputs is newer than the
# stamp. This makes a no-op `make run_all` as fast as `make run`.
patina-qemu-ec: $(UEFI_EC_STAMP)

$(UEFI_EC_STAMP): $(UEFI_EC_DEPS) | builder-image
	$(call GROUP,Build UEFI with EC)
	$(PREPARE_FEATURE_OVERLAY)
	@$(DC_RUN) -w $(STUART_WORKDIR) -- stuart_setup -c $(STUART_PLATFORM_BUILD) FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)
	@$(DC_RUN) -w $(STUART_WORKDIR) -- stuart_update -c $(STUART_PLATFORM_BUILD) FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)
	@$(DC_RUN) -w $(STUART_WORKDIR) -- stuart_build -c $(STUART_PLATFORM_BUILD) \
		HAF_TFA_BUILD=TRUE \
		BLD_*_TPM2_ENABLE=TRUE \
		MSSP_RUST_BIN_FILE=$(SECURE_SERVICES_BUILD_DC)/qemu-ec-sp.bin \
		MSSP_RUST_DTS_FILE=$(SECURE_SERVICES_BUILD_DC)/qemu-ec-sp.dts \
		FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)
	$(call ENDGROUP)
	@touch $@

builder-shell: builder-image
	@$(DC_RUN) --shell

run: builder-image
	$(PREPARE_FEATURE_OVERLAY)
	@REAL_QEMU=$(QEMU_PATH) EC_I2C_SOCK=$(EC_I2C_SOCK) EC_GPIO_SOCK=$(EC_GPIO_SOCK) \
		$(DC_RUN) -w $(STUART_WORKDIR) -- \
		stuart_build -c $(STUART_PLATFORM_BUILD) --flashonly GDB_SERVER=5555 SERIAL_PORT=56789 TPM_DEV=$(TPM_DEV) PATH_TO_OS=$(PATH_TO_OS) QEMU_PATH=$(QEMU_EC_WRAPPER_DC) FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)

clean:
	@echo "=== Cleaning UEFI build artifacts ==="
	cd $(REPO_ROOT_IN_HOST)/mod/uefi/patina-qemu && rm -rf Build Conf
	rm -rf $(FEATURE_OVERLAY_HOST)
	rm -f $(UEFI_EC_STAMP)

.PHONY : all builder-image builder-shell patina-qemu patina-qemu-ec run clean

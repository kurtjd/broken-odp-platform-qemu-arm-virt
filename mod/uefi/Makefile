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

define PREPARE_FEATURE_OVERLAY
	@$(DC_RUN) -- rm -rf $(FEATURE_OVERLAY_DC)
	@$(DC_RUN) -- mkdir -p $(FEATURE_OVERLAY_DC)/QemuArmVirtPkg
	@$(DC_RUN) -- rsync -a $(PATINA_FEATURE_BASE_DC)/ $(FEATURE_OVERLAY_DC)/QemuArmVirtPkg/
	@$(DC_RUN) -- rsync -a $(FEATURE_SOURCE_DC)/ $(FEATURE_OVERLAY_DC)/QemuArmVirtPkg/
endef

# TPM is enabled for the QEMU ARM VIRT build by default. Callers can
# override TPM_DEV at invocation time, e.g. `make run TPM_DEV=/tmp/swtpm.sock`.
TPM_DEV ?= /tmp/mytpm1/swtpm-sock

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
patina-qemu-ec: builder-image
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

builder-shell: builder-image
	@$(DC_RUN) --shell

run: builder-image
	$(PREPARE_FEATURE_OVERLAY)
	@$(DC_RUN) -w $(STUART_WORKDIR) -- \
		stuart_build -c $(STUART_PLATFORM_BUILD) --flashonly GDB_SERVER=5555 SERIAL_PORT=56789 TPM_DEV=$(TPM_DEV) PATH_TO_OS=$(PATH_TO_OS) QEMU_PATH=$(QEMU_PATH) FEATURE_CONFIG_PATH=$(FEATURE_OVERLAY_DC)

clean:
	@echo "=== Cleaning UEFI build artifacts ==="
	cd $(REPO_ROOT_IN_HOST)/mod/uefi/patina-qemu && rm -rf Build Conf
	rm -rf $(FEATURE_OVERLAY_HOST)

.PHONY : all builder-image builder-shell patina-qemu patina-qemu-ec run clean

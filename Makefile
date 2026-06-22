# Primary Makefile for the ODP QEMU SBSA Platform firmware build system.
#
# SPDX-License-Identifier: MIT
#

include Common.mk

# TPM socket path used by QEMU's emulator TPM backend during `make run`.
# Override at invocation time if needed, e.g.:
#   make run TPM_DEV=/tmp/other-swtpm/swtpm-sock
TPM_DEV ?= /tmp/mytpm1/swtpm-sock

# Unix sockets used to connect QEMU's virtual I2C controller and PL061 GPIO
# to an external embedded controller (EC) QEMU instance during `make run`.
# The EC side creates the socket servers; this QEMU connects as a client.
# Set to empty to disable, e.g. `make run EC_I2C_SOCK= EC_GPIO_SOCK=`.
EC_I2C_SOCK ?= /tmp/qemu-ec-i2c.sock
EC_GPIO_SOCK ?= /tmp/qemu-ec-gpio.sock

# ------------------------------------------------------------
# Default target — builds all artifacts (does not run tests).
# Use `make e2e-test` to run the full test suite (serial-link
# smoke test + e2e tests against the secure partition).
# ------------------------------------------------------------
all: mod
	$(MAKE) -C e2e-tests build

# ------------------------------------------------------------
# mod/ — secure-services, uefi, and ec live under mod/Makefile.
# Top-level just delegates so that mod-specific impl details
# (cargo invocations, build flavors, etc.) stay encapsulated.
# ------------------------------------------------------------
mod:
	$(MAKE) -C mod all

# Convenience aliases so `make ec`, `make uefi`, etc. still work from
# the top level. Each delegates to the like-named target in mod/Makefile.
secure-services secure-services-test uefi ec:
	$(MAKE) -C mod $@

# ------------------------------------------------------------
# Run QEMU using UEFI flash-only flow
# ------------------------------------------------------------
# Converts the prebuilt OS VHDX to qcow2 (reusing the same
# `qemu-img convert` rule as `make -C postbuild/os run`) and boots it
# via PATH_TO_OS. Override PATH_TO_OS to boot a different image.
OS_QCOW2 := postbuild/os/build/winvos.qcow2
PATH_TO_OS ?= $(REPO_ROOT_IN_HOST)/$(OS_QCOW2)

run:
	@mkdir -p "$(dir $(TPM_DEV))"
	$(MAKE) -C postbuild/os qcow2
	$(MAKE) -C mod/uefi run TPM_DEV=$(TPM_DEV) PATH_TO_OS=$(PATH_TO_OS) QEMU_PATH=$(QEMU_PATH) EC_I2C_SOCK=$(EC_I2C_SOCK) EC_GPIO_SOCK=$(EC_GPIO_SOCK)

# ------------------------------------------------------------
# Run EC + host together (co-simulation)
# ------------------------------------------------------------
# Spawns both QEMU instances in a split tmux window with a single command:
#   * left pane  — the EC firmware (dev-qemu, riscv32), which creates the
#     I2C-target and GPIO unix-socket servers.
#   * right pane — the host ARM firmware (aarch64) via `make run`, which
#     connects to those sockets as a client.
# The two QEMUs therefore talk over the I2C and GPIO sockets. The orchestrator
# (scripts/run-ec.sh) waits for the EC's sockets before starting the host side.
run_all: ec uefi
	@mkdir -p "$(dir $(TPM_DEV))"
	$(MAKE) -C postbuild/os qcow2
	@$(DC_RUN) -- env \
		EC_I2C_SOCK=$(EC_I2C_SOCK) EC_GPIO_SOCK=$(EC_GPIO_SOCK) \
		TPM_DEV=$(TPM_DEV) PATH_TO_OS=$(PATH_TO_OS) QEMU_PATH=$(QEMU_PATH) \
		bash scripts/run-ec.sh

# ------------------------------------------------------------
# Run only the EC (dev-qemu) instance
# ------------------------------------------------------------
# Builds and launches just the embedded-controller QEMU (riscv32) via the
# dev-qemu cargo runner (qemu-ec.sh). It creates the I2C-target and GPIO
# unix-socket servers and bridges UART0 to a PTY (printed on startup) that you
# can attach a terminal to, e.g. `picocom -b 115200 /dev/pts/N`.
# Use `make run_all` to co-run this together with the host ARM firmware.
EC_QEMU_PATH ?= /usr/local/bin/qemu-system-riscv32

run_ec:
	@rm -f "$(EC_I2C_SOCK)" "$(EC_GPIO_SOCK)"
	@$(DC_RUN) -w mod/ec/platform/dev-qemu -- env \
		QEMU=$(EC_QEMU_PATH) \
		EC_I2C_SOCK=$(EC_I2C_SOCK) EC_GPIO_SOCK=$(EC_GPIO_SOCK) \
		cargo run --release


# ------------------------------------------------------------
# Run E2E tests against the secure partition
# ------------------------------------------------------------
# Two phases:
#   1. Serial-link smoke test (EC<->SBSA via PTY) using the default
#      secure-services build.
#   2. Full e2e suite — rebuild secure-services with test-bypass
#      features, rebuild uefi with the test SP embedded, run tests.
# Order matters: phase 2 clobbers the default secure-services binary,
# so the serial-link test must run first.
e2e-test: ec uefi
	$(MAKE) -C e2e-tests test-serial
	$(MAKE) -C mod secure-services-test
	$(MAKE) -C mod uefi-only
	$(MAKE) -C e2e-tests test

# ------------------------------------------------------------
# Clean everything
# ------------------------------------------------------------
clean:
	$(MAKE) -C mod clean
	$(MAKE) -C e2e-tests clean

.PHONY: all mod secure-services secure-services-test uefi ec run run_ec run_all e2e-test clean

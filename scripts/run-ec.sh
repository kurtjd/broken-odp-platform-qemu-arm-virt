#!/usr/bin/env bash
# Co-run the EC firmware and the host SBSA firmware as two QEMU instances in a
# split tmux window so they communicate over the I2C and GPIO unix sockets.
#
# SPDX-License-Identifier: MIT
#
# Layout:
#   left pane  — host SBSA QEMU (aarch64) via `make run`. Connects to the EC's
#                sockets as a client and waits for them before starting.
#   right pane — EC dev-qemu (riscv32). Creates the I2C-target + GPIO socket
#                servers (server=on) via the dev-qemu cargo runner (qemu-ec.sh).
#
# Must run inside the devcontainer (uses the in-container qemu-system-riscv32
# with `ec` machine support). The root Makefile's `run_all` target invokes this
# via dc-run.sh so it always lands inside the container.
#
# Environment (all optional; defaults match the Makefile):
#   EC_I2C_SOCK   I2C-target socket path  (default /tmp/qemu-ec-i2c.sock)
#   EC_GPIO_SOCK  GPIO socket path        (default /tmp/qemu-ec-gpio.sock)
#   QEMU          EC qemu-system-riscv32  (default /usr/local/bin/qemu-system-riscv32)
#   TMUX_SESSION  tmux session name       (default ec-sbsa)
# TPM_DEV, PATH_TO_OS and QEMU_PATH (if set) are forwarded to `make run`.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

EC_I2C_SOCK="${EC_I2C_SOCK:-/tmp/qemu-ec-i2c.sock}"
EC_GPIO_SOCK="${EC_GPIO_SOCK:-/tmp/qemu-ec-gpio.sock}"
EC_QEMU="${QEMU:-/usr/local/bin/qemu-system-riscv32}"
SESSION="${TMUX_SESSION:-ec-sbsa}"
EC_DIR="$REPO_ROOT/mod/ec/platform/dev-qemu"

command -v tmux >/dev/null 2>&1 || {
    echo "error: tmux is required (it is installed via .devcontainer/Dockerfile;" >&2
    echo "       on an older image run: sudo apt-get install -y tmux)" >&2
    exit 1
}
[ -x "$EC_QEMU" ] || {
    echo "error: EC qemu not found or not executable: $EC_QEMU" >&2
    echo "       set QEMU=/path/to/qemu-system-riscv32 (needs 'ec' machine support)" >&2
    exit 1
}

# Stale sockets from a previous run would make the EC's socket *server* fail to
# bind; the EC owns them, so clear them before it starts.
rm -f "$EC_I2C_SOCK" "$EC_GPIO_SOCK"

# Right pane: EC firmware. The cargo runner (qemu-ec.sh) creates the sockets.
# Point QEMU at the in-container binary so it does not try to docker-pull.
ec_cmd="cd $(printf %q "$EC_DIR") && \
QEMU=$(printf %q "$EC_QEMU") \
EC_I2C_SOCK=$(printf %q "$EC_I2C_SOCK") \
EC_GPIO_SOCK=$(printf %q "$EC_GPIO_SOCK") \
cargo run --release"

# Left pane: host SBSA firmware. Wait for the EC sockets (up to ~5 min) so the
# client QEMU does not race the EC's server, then launch via the normal target.
host_cmd="echo 'Waiting for EC sockets...'
for _ in \$(seq 1 600); do
    [ -S $(printf %q "$EC_I2C_SOCK") ] && [ -S $(printf %q "$EC_GPIO_SOCK") ] && break
    sleep 0.5
done
cd $(printf %q "$REPO_ROOT") && make run \
    EC_I2C_SOCK=$(printf %q "$EC_I2C_SOCK") \
    EC_GPIO_SOCK=$(printf %q "$EC_GPIO_SOCK")${TPM_DEV:+ TPM_DEV=$(printf %q "${TPM_DEV:-}")}${PATH_TO_OS:+ PATH_TO_OS=$(printf %q "${PATH_TO_OS:-}")}${QEMU_PATH:+ QEMU_PATH=$(printf %q "${QEMU_PATH:-}")}"

# Recreate the session fresh each run.
tmux kill-session -t "$SESSION" 2>/dev/null || true

# Keep panes alive after the inner command exits so logs/errors stay visible.
# Left pane (0.0) = host SBSA, right pane (0.1) = EC.
tmux new-session  -d -s "$SESSION" -n qemu \
    "bash -lc $(printf %q "$host_cmd"); echo; echo '[host QEMU exited - press enter to close]'; read -r"
tmux split-window -h -t "$SESSION":0 \
    "bash -lc $(printf %q "$ec_cmd"); echo; echo '[EC QEMU exited - press enter to close]'; read -r"

tmux set-option  -t "$SESSION" mouse on
tmux select-pane -t "$SESSION":0.0

# If we are already inside a tmux session, attaching would nest; switch instead.
if [ -n "${TMUX:-}" ]; then
    tmux switch-client -t "$SESSION"
else
    exec tmux attach-session -t "$SESSION"
fi

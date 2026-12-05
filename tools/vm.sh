#!/usr/bin/env bash
# Run a QNX 8.0 QEMU image made with mkqnximage, with no root on the host: user-mode networking,
# ssh forwarded to 127.0.0.1:$VM_PORT. (mkqnximage --run wants a bridged network set up with sudo.)
#   tools/vm.sh tick HZ           build output/ifs-tick.bin: the same IFS with procnto -C HZ (QNX 8.0
#                                 sets the system tick at boot only; 10000 Hz = a 100 us tick)
#   tools/vm.sh start | stop | status | ssh [command...] | push <file>... (to /data/home/root)
# Settings: VM_DIR   the mkqnximage directory (holds output/ifs.bin and output/disk-qemu)
#           VM_KEY   ssh private key given to mkqnximage --ssh-ident
#           VM_IFS   IFS to boot (default output/ifs-tick.bin if it exists, else output/ifs.bin)
#           VM_PORT  default 2222;  QEMU_ROOT  a QEMU unpacked from distro packages, if not installed
set -euo pipefail
VM_DIR="${VM_DIR:?set VM_DIR to the mkqnximage directory}"
VM_KEY="${VM_KEY:?set VM_KEY to the ssh private key}"
PORT="${VM_PORT:-2222}"
PIDFILE="$VM_DIR/qemu.pid"
SSH_OPTS=(-i "$VM_KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5)
running() { [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; }

case "${1:-}" in
tick)
    HZ="${2:?usage: vm.sh tick HZ}"
    command -v mkifs >/dev/null || { echo "mkifs not found: source qnxsdp-env.sh first" >&2; exit 1; }
    B="$VM_DIR/output/build/ifs.build"
    grep -q 'procnto' "$B" || { echo "no procnto line in $B" >&2; exit 1; }
    sed -E "/^[^#]*procnto-/s/(procnto-[a-z-]+)( -C [0-9,]+)?/\1 -C $HZ/" "$B" > "$VM_DIR/output/build/ifs-tick.build"
    (cd "$VM_DIR" && mkifs output/build/ifs-tick.build output/ifs-tick.bin)
    echo "built $VM_DIR/output/ifs-tick.bin with procnto -C $HZ ($((1000000000 / HZ)) ns tick)" ;;
start)
    running && { echo "already running (pid $(cat "$PIDFILE"))"; exit 0; }
    IFS_BIN="${VM_IFS:-}"
    [ -z "$IFS_BIN" ] && { [ -f "$VM_DIR/output/ifs-tick.bin" ] && IFS_BIN=output/ifs-tick.bin || IFS_BIN=output/ifs.bin; }
    [ -f "$VM_DIR/$IFS_BIN" ] || { echo "no $IFS_BIN in $VM_DIR" >&2; exit 1; }
    if command -v qemu-system-x86_64 >/dev/null; then QEMU=qemu-system-x86_64; LIBS=""; DATA=()
    elif [ -z "${QEMU_ROOT:-}" ]; then echo "qemu-system-x86_64 not found (apt install qemu-system-x86, or set QEMU_ROOT)" >&2; exit 1
    else
        QEMU="$QEMU_ROOT/usr/bin/qemu-system-x86_64"
        LIBS="$QEMU_ROOT/usr/lib/x86_64-linux-gnu:$QEMU_ROOT/lib/x86_64-linux-gnu"
        DATA=(-L "$QEMU_ROOT/usr/share/qemu" -L "$QEMU_ROOT/usr/share/seabios")
    fi
    ACCEL=(-cpu max)                       # plain emulation: QNX 8.0 does not boot on QEMU's default CPU model
    [ -w /dev/kvm ] && ACCEL=(--enable-kvm -cpu host)
    cd "$VM_DIR"
    # The raw disk, not disk-qemu.vmdk: QEMU rewrites that 512-byte descriptor on each boot until it breaks.
    LD_LIBRARY_PATH="${LIBS:-${LD_LIBRARY_PATH:-}}" "$QEMU" "${DATA[@]}" -smp 2 "${ACCEL[@]}" -m 1G \
        -drive file=output/disk-qemu,format=raw,if=ide,id=drv0 \
        -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$PORT-:22" -device virtio-net-pci,netdev=net0,romfile= \
        -object rng-random,filename=/dev/urandom,id=rng0 -device virtio-rng-pci,rng=rng0 \
        -kernel "$IFS_BIN" -display none -serial "file:$VM_DIR/serial.log" -monitor none \
        -daemonize -pidfile "$PIDFILE"
    echo "started $IFS_BIN (pid $(cat "$PIDFILE")); waiting for ssh"
    for _ in $(seq 1 90); do
        ssh "${SSH_OPTS[@]}" root@127.0.0.1 true 2>/dev/null && { echo "ssh is up"; exit 0; }
        sleep 2
    done
    echo "ssh did not come up; see $VM_DIR/serial.log" >&2; exit 1 ;;
stop)   running && kill "$(cat "$PIDFILE")" && echo stopped || echo "not running"; rm -f "$PIDFILE" ;;
status) running && echo "running (pid $(cat "$PIDFILE"))" || echo "not running" ;;
ssh)    shift; ssh "${SSH_OPTS[@]}" root@127.0.0.1 "$@" ;;
push)   shift; scp -q -i "$VM_KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "$@" root@127.0.0.1:/data/home/root/ ;;
*)      echo "usage: vm.sh tick HZ | start | stop | status | ssh [command] | push <files>" >&2; exit 2 ;;
esac

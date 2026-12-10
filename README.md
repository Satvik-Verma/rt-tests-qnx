# rt-tests-qnx: cyclictest and hackbench for QNX OS 8.0

This repository ports two tools from the Linux real-time test suite
[rt-tests](https://git.kernel.org/pub/scm/utils/rt-tests/rt-tests.git) to QNX OS 8.0 (QNX SDP 8.0):

- **cyclictest** measures timer wake-up latency: a thread at a real-time priority asks to wake at a
  fixed interval, and cyclictest records how late each wake-up is. It is the standard way Linux
  PREEMPT_RT latency is measured and quoted.
- **hackbench** creates scheduler and IPC load (groups of processes passing messages over sockets),
  used as background stress while cyclictest runs.

With the same two tools on QNX and on Linux, a team can run the same test on both systems and
compare the numbers like for like.

The port is a set of patches against the pinned upstream release **v2.11**, plus a build script.
Upstream is referenced by URL and cloned at build time; it is not copied into this repository.

## Why

On 2026-11-30 the official `qnx-ports` GitHub organisation had about 250 repositories, including
htop, btop, sysbench and iperf, but no rt-tests, cyclictest or stress-ng, and a web search found no
QNX 8.0 port of cyclictest.

## Contents

| Path | What |
|---|---|
| `patches/` | 11 patches for rt-tests v2.11 (`git format-patch v2.11..qnx8`) |
| `build-qnx.sh` | clones v2.11, applies the patches, builds x86_64 and aarch64le into `out/<arch>/` |
| `tools/vm.sh` | boots a QNX 8.0 QEMU image without root, optionally with a different system tick |
| `tools/plot_hist.py` | turns cyclictest `-h` histograms into PNGs (matplotlib) |
| `RESULTS.md` | measurements on a QEMU image, with the method for each run |
| `TUTORIAL.md` | measure your QNX target's timer latency in 10 minutes |
| `results/` | raw run outputs and histogram images |

## Quick start

Needs: Linux host, git, QNX SDP 8.0 (`qcc`, `mkifs`, `mkqnximage`), QEMU for a test image.

```bash
source ~/qnx800/qnxsdp-env.sh
./build-qnx.sh                     # out/x86_64/{cyclictest,hackbench}, out/aarch64le/{...}

# a QEMU test image; mkqnximage needs an empty directory, so the ssh key lives next to it
mkdir -p ~/qnxvm/image
ssh-keygen -t ed25519 -N '' -f ~/qnxvm/key
(cd ~/qnxvm/image && mkqnximage --type=qemu --arch=x86_64 --ssh-ident=../key.pub --hostname=rttests --noprompt)

export VM_DIR=~/qnxvm/image VM_KEY=~/qnxvm/key
tools/vm.sh tick 10000             # optional: a 100 us system tick instead of the 1 ms default
tools/vm.sh start
tools/vm.sh push out/x86_64/cyclictest out/x86_64/hackbench
tools/vm.sh ssh 'cd /data/home/root && ./cyclictest -m -p 80 -t1 -i 1000 -l 10000 -q'
tools/vm.sh stop
```

On a real target, copy `out/<arch>/cyclictest` and `hackbench` over and run them as root.

## QNX-specific options

| Option | What it does |
|---|---|
| `--qnx-pulse` | Each measurement thread creates a private channel (`ChannelCreate`, `ConnectAttach`) and a kernel timer (`TimerCreate`) whose expiry is delivered as a pulse at the thread's own priority, and waits in `MsgReceivePulse` instead of `clock_nanosleep`. This is how QNX applications usually run periodic work. The timer is armed one-shot for each period after the previous measurement, so exactly one pulse is outstanding and an overrun is never mistaken for a short latency. |
| `--qnx-hrt` | High-resolution timers: a 1 ns timer tolerance, set as the process default with `procmgr_timer_tolerance()` (this covers `clock_nanosleep`) and on the pulse timer with `TimerSettime(TIMER_TOLERANCE)`. Needs the `PROCMGR_AID_HIGH_RESOLUTION_TIMER` ability; root has it. |
| `--clock-period=NS` | On QNX 8.0, `ClockPeriod()` can no longer change the system tick at run time (it returns ENOTSUP; the tick is set at boot with `procnto -C <Hz>`). The option reports this and prints the `-C` value to boot with. Every run prints the current tick (`# QNX clock period: ... ns`). |

The tick matters: with the default 1 ms tick, ordinary timers fire on tick boundaries, so most of
the measured latency is waiting for the next tick. `tools/vm.sh tick 10000` builds a copy of the
image's IFS with `procnto -C 10000` (a 100 us tick).

## What is turned off on QNX, and why

| Feature | On QNX |
|---|---|
| NUMA mode (`--numa`) | QNX has no libnuma; reported as unavailable. `-a` CPU affinity works, through the thread runmask (`ThreadCtl(_NTO_TCTL_RUNMASK_GET_AND_SET_INHERIT)`). |
| `SCHED_DEADLINE`, `SCHED_BATCH`, `SCHED_IDLE` | Not QNX policies; refused. FIFO, RR and OTHER work. |
| `--smi` | Needs Linux MSR devices; stops with a one-line message. |
| `--tracemark` | Writes to the Linux ftrace marker file; warns and is ignored. QNX kernel traces come from tracelogger. |
| raising `RLIMIT_RTPRIO` | Not a QNX limit; skipped. Priority is governed by process abilities. |
| `/proc/loadavg` in the status line | Not on QNX; shows `n/a`. |
| `/dev/cpu_dma_latency` | Not on QNX; upstream already only warns. |
| `--deepest-idle-state` | Needs libcpupower; not built. |

Other changes: QNX's `sched_setscheduler(0, ...)` applies to the process, while Linux applies it to
the calling thread, so cyclictest's threads set their own priority with `pthread_setschedparam()`.
The `-x` (POSIX timer) mode delivers its signal with `SIGEV_SIGNAL_THREAD`.

## Limits

- The measurements in `RESULTS.md` come from QEMU without KVM on a shared desktop host. They show
  that the tools and options work and how the options compare on that setup; they are not hardware
  latency numbers. Maximums of tens of milliseconds there come from emulation.
- aarch64le builds without errors but has not been run.
- hackbench was run in its default process mode with sockets only.
- Only cyclictest and hackbench are ported; the other rt-tests programs are not built.

## Licence

GPL-2.0-or-later, like rt-tests. See `LICENSE` (the GPL v2 text) and `NOTICE`.

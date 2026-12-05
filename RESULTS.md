# Results: cyclictest on a QNX 8.0 QEMU image, 100 us tick

**Read this first.** These runs used QEMU **without KVM** (full emulation, 2 virtual CPUs, 1 GB) on
a shared desktop host. They show that the port and its QNX options work, and how the options
compare on that setup. They are not hardware latency numbers: on emulated CPUs a "wake-up" includes
emulation delays, and the maximums (tens of milliseconds) come from the host, not from QNX. Run the
same commands on real hardware for real numbers (see `TUTORIAL.md`).

## Setup

- Target: QNX OS 8.0.0 x86_64 image made with `mkqnximage --type=qemu`, booted with `tools/vm.sh`.
  `results/runs/10-target.txt` shows `uname`, `pidin info` and the tick.
- System tick 100 us: the image's IFS rebuilt with `procnto -C 10000` (`tools/vm.sh tick 10000`).
  Every run prints `# QNX clock period: 100000 ns`.
- All cyclictest runs: `-m` (lock memory), `-p 80` (SCHED_FIFO 80), interval 1000 us, absolute
  wake-up times (the default).
- "1 thread": `-t1 -l 10000` (10,000 wake-ups). "2 threads": `-t -a -h 200 -l 20000` (one thread
  per CPU, pinned with `-a`, 20,000 wake-ups each, histogram up to 200 us).
- Load: `hackbench -l 100` restarted in a loop for the whole cyclictest run (default process mode:
  10 groups, 400 tasks). One `hackbench -l 100` alone took 45.9 s on this image
  (`results/runs/14-hackbench-l100-alone.txt`).
- `nanosleep` = upstream's default `clock_nanosleep(TIMER_ABSTIME)` path; `pulse` = `--qnx-pulse`;
  `+hrt` = `--qnx-hrt`.
- Measured 2026-12-05. The pulse runs come from a later boot of the same image than the nanosleep
  runs, after the final `--qnx-pulse` change.

## Latency (us): min / avg / max

| Run | clock_nanosleep | --qnx-pulse |
|---|---|---|
| idle, 1 thread (11 / 12) | 3 / 325 / 17250 | 88 / 226 / 19960 |
| idle, 2 threads, thread 0 and 1 (13 / 13p) | 6, 3 / 324, 286 / 39137, 39245 | 35, 40 / 188, 192 / 24451, 24382 |
| hackbench load, 2 threads (16 / 16p) | 4, 4 / 775, 804 / 19555, 18549 | 53, 36 / 152, 181 / 26362, 26560 |
| idle, 1 thread, +hrt (17 / 17p) | 6 / 309 / 31708 | 26 / 156 / 19068 |
| hackbench load, 2 threads, +hrt (18 / 18p) | 5, 4 / 788, 752 / 30494, 29060 | 31, 28 / 142, 130 / 24239, 8197 |

Samples above the 200 us histogram range, per thread (out of 20,000):

| Run | clock_nanosleep | --qnx-pulse |
|---|---|---|
| idle, 2 threads | 5222, 3397 | 5568, 5859 |
| hackbench load | 6877, 7197 | 2082, 6155 |
| hackbench load, +hrt | 7179, 5671 | 1506, 1182 |

What the table shows on this setup:

- Under hackbench load, the pulse path averaged 130 to 181 us, against 752 to 804 us for
  `clock_nanosleep`. Idle, it averaged 156 to 226 us against 286 to 325 us.
- The pulse path has a higher minimum (26 to 88 us against 3 to 6 us). It re-arms its timer after
  each measurement; that kernel call and the pulse delivery are part of each cycle.
- `--qnx-hrt` changed little for `clock_nanosleep` here; for the pulse path under load it reduced
  the samples above 200 us (1506 and 1182, against 2082 and 6155). With so much emulation noise,
  treat this as a direction to check on hardware, not a result.
- Maximums are emulation pauses and say nothing about QNX.

## Histograms

1 us buckets, log scale, up to 200 us. Made with `tools/plot_hist.py` from the `-h 200` runs.

| | clock_nanosleep | --qnx-pulse |
|---|---|---|
| idle | ![](results/img/13-idle-2threads-hist-nanosleep.png) | ![](results/img/13p-idle-2threads-hist-pulse.png) |
| hackbench load | ![](results/img/16-load-2threads-hist-nanosleep.png) | ![](results/img/16p-load-2threads-hist-pulse.png) |
| hackbench load, +hrt | ![](results/img/18-load-2threads-hist-hrt-nanosleep.png) | ![](results/img/18p-load-2threads-hist-hrt-pulse.png) |

## The commands, as run

Each file in `results/runs/` starts with the exact command line. For the load runs:

```sh
rm -f /tmp/hb.stop
(while [ ! -f /tmp/hb.stop ]; do ./hackbench -l 100 >/dev/null 2>&1; done &)
sleep 3
./cyclictest -m -p 80 -q -t -a -h 200 -l 20000 [--qnx-pulse] [--qnx-hrt]
touch /tmp/hb.stop        # then wait until no hackbench is left before the next run
```

`results/runs/19-clock-period-message.txt` shows `--clock-period=100000` on QNX 8.0: `ClockPeriod()`
returns ENOTSUP and cyclictest prints the `procnto -C` value to boot with instead.
`results/runs/12a-pulse-sanity-verbose.txt` lists 20 single wake-ups in `--qnx-pulse` mode (`-v`).

## Not measured

- Real hardware, x86_64 or ARM. aarch64le binaries build but were not run.
- The default 1 ms tick with the final binaries.
- Longer runs (hours), other priorities, other intervals.

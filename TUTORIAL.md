# Measure your QNX target's timer latency in 10 minutes

You need: a Linux host with QNX SDP 8.0 installed, and a QNX 8.0 target you can reach over ssh as
root (a board, or the QEMU image from the README's quick start).

## 1. Build (2 minutes)

```bash
git clone <this repository> rt-tests-qnx && cd rt-tests-qnx
source ~/qnx800/qnxsdp-env.sh
./build-qnx.sh x86_64          # or aarch64le for an ARM board
ls out/x86_64                  # cyclictest  hackbench
```

## 2. Copy to the target (1 minute)

```bash
scp out/x86_64/cyclictest out/x86_64/hackbench root@TARGET:/data/home/root/
```

With the QEMU image: `export VM_DIR=... VM_KEY=...; tools/vm.sh start; tools/vm.sh push out/x86_64/*`.

## 3. Check the tick (1 minute)

```sh
cd /data/home/root
./cyclictest -m -p 80 -t1 -i 1000 -l 10 -q
```

The first lines include `# QNX clock period: 1000000 ns`. That is the system tick: 1 ms by default.
Ordinary QNX timers fire on tick boundaries, so with a 1 ms tick most of the latency you measure is
waiting for the next tick. Two ways to measure finer:

- Boot with a shorter tick: add `-C 10000` (Hz, so 100 us) to the `procnto` line of your IFS build
  file and rebuild the IFS. QNX 8.0 cannot change the tick at run time; `--clock-period` will say so.
  For the QEMU image, `tools/vm.sh tick 10000` does this.
- Or use high-resolution timers for the measurement threads: `--qnx-hrt`.

## 4. Measure idle (2 minutes)

```sh
./cyclictest -m -p 80 -t -a -h 200 -l 20000 -q
```

One thread per CPU, each pinned to its CPU, priority 80 FIFO, a wake-up every 1 ms, 20,000 times.
The summary lines at the end give min, average and max latency in microseconds per thread; the
table above them is the histogram (column 1 = microseconds, then one column per thread).

## 5. Measure under load (3 minutes)

```sh
rm -f /tmp/hb.stop
(while [ ! -f /tmp/hb.stop ]; do ./hackbench -l 100 >/dev/null 2>&1; done &)
sleep 3
./cyclictest -m -p 80 -t -a -h 200 -l 20000 -q
touch /tmp/hb.stop
```

hackbench keeps 400 processes passing messages over sockets while cyclictest runs. Wait until
`pidin | grep hackbench` shows nothing before the next run.

## 6. Compare the QNX way of waiting (1 minute)

```sh
./cyclictest -m -p 80 -t -a -h 200 -l 20000 -q --qnx-pulse
```

The same measurement, but each thread waits for a kernel timer pulse in `MsgReceivePulse`, the way
QNX applications usually run periodic work. Add `--qnx-hrt` to either command for high-resolution
timers.

## 7. Plot (optional)

Save each run's output to a file whose name contains `hist`, put it in `results/runs/`, and run
`python3 tools/plot_hist.py` (needs matplotlib). The PNGs go to `results/img/`.

## Reading the numbers

- Compare averages and the share of samples above your deadline, not single maximums.
- On a virtual machine without hardware virtualization, the numbers include emulation delays.
  Use real hardware for numbers you will quote.

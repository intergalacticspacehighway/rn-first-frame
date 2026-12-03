#!/bin/zsh
# usage: bench.sh <label> <bundle-id> <runs> [ENV=VALUE ...]  (extra env is passed to the app)
B=${0:A:h}; SIM=${SIM:?set SIM to the Simulator UDID}
label=$1; bid=$2; runs=$3; shift 3
out=$B/results/$label.jsonl; rm -f $out
envs=(); for kv in "$@"; do envs+=("SIMCTL_CHILD_$kv"); done
xcrun simctl terminate $SIM $bid 2>/dev/null; sleep 1
for i in $(seq 1 $runs); do
  env SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=$B/probe/probe.dylib SIMCTL_CHILD_BENCH_OUT=$out SIMCTL_CHILD_BENCH_LABEL=$label $envs \
    xcrun simctl launch $SIM $bid > /dev/null
  sleep 5
  xcrun simctl terminate $SIM $bid 2>/dev/null; sleep 1
done
xcrun simctl terminate $SIM $bid 2>/dev/null
python3 $B/analyze.py $out

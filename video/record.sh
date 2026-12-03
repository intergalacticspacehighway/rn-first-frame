#!/bin/zsh
# Records N launches of each app, each from the home screen, one .mov per launch.
cd ${0:A:h}; DEV=${DEV:?set DEV to the iPhone UDID};  N=${N:-6}
mkdir -p rec
for i in $(seq 1 $N); do
  for app in nitro rn; do
    if [[ $app == nitro ]]; then bid=dev.launchbench.nitro; env_json="{\"BENCH_LABEL\":\"video-nitro-$i\"}"
    else bid=dev.launchbench.rn; env_json="{\"BENCH_LABEL\":\"video-rn-$i\",\"BENCH_RN_MODE\":\"early\"}"; fi
    sleep 2   # home screen, still
    ./screenrec rec/$app-$i.mov rec/$app-$i.csv 6 > rec/$app-$i.log 2>&1 &
    rec=$!
    # wait until the capture runs, then one more second of still home screen
    for w in $(seq 1 100); do grep -q "recording" rec/$app-$i.log && break; sleep 0.1; done
    sleep 1
    xcrun devicectl device process launch --device $DEV --terminate-existing --environment-variables "$env_json" \
      --json-output rec/$app-$i.launch.json $bid > /dev/null 2>&1
    wait $rec
    sleep 2.5  # let the probe write its result (4 s after launch)
    pid=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["result"]["process"]["processIdentifier"])' rec/$app-$i.launch.json 2>/dev/null)
    [[ -n $pid ]] && xcrun devicectl device process terminate --device $DEV --pid $pid > /dev/null 2>&1
    echo "$app-$i frames: $(($(wc -l < rec/$app-$i.csv) - 1))"
  done
done
for bid in dev.launchbench.nitro dev.launchbench.rn; do
  xcrun devicectl device copy from --device $DEV --domain-type appDataContainer --domain-identifier $bid \
    --source Documents/bench.jsonl --destination rec/$bid.jsonl > /dev/null 2>&1
done
grep -h '"label":"video-' rec/*.jsonl > rec/probe.jsonl; wc -l < rec/probe.jsonl

#!/bin/zsh
# usage: devbench.sh <label> <bundle-id> <runs> [ENV=VALUE ...]   (iPhone over USB; extra env is passed to the app)
B=${0:A:h}; DEV=${DEV:?set DEV to the iPhone UDID (xcrun devicectl list devices)}
label=$1; bid=$2; runs=$3; shift 3
env_json=$(python3 -c 'import json,sys; d=dict(a.split("=",1) for a in sys.argv[2:]); d["BENCH_LABEL"]=sys.argv[1]; print(json.dumps(d))' $label "$@")
tmp=$(mktemp -d)
for i in $(seq 1 $runs); do
  xcrun devicectl device process launch --device $DEV --terminate-existing --environment-variables "$env_json" \
    --json-output $tmp/launch.json $bid > /dev/null 2>&1 || echo "launch $i failed"
  pid=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["result"]["process"]["processIdentifier"])' $tmp/launch.json 2>/dev/null)
  sleep 5
  [[ -n $pid ]] && xcrun devicectl device process terminate --device $DEV --pid $pid > /dev/null 2>&1
  sleep 1
done
xcrun devicectl device copy from --device $DEV --domain-type appDataContainer --domain-identifier $bid \
  --source Documents/bench.jsonl --destination $tmp/all.jsonl > /dev/null 2>&1 || echo "copy failed"
grep "\"label\":\"$label\"" $tmp/all.jsonl > $B/results/dev-$label.jsonl
python3 $B/analyze.py $B/results/dev-$label.jsonl

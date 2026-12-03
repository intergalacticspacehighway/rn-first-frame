#!/bin/zsh
# Four-way final run, probe v3. The swap slot (dev.launchbench.nitro) holds one app at a time; RN stays installed.
# usage: DEV=<device UDID> EXACT_APP=... UIKIT_APP=... NITRO_APP=... bench/run-final.sh <output dir>
# React Native (dev.launchbench.rn) must already be installed. The other three apps are built with the bundle ID
# dev.launchbench.nitro and take turns in one app slot (a free Apple team allows only 3 apps on a device).
F=${1:?output dir}; mkdir -p $F/img $F/traces
DEV=${DEV:?set DEV to the device UDID}; SLOT=dev.launchbench.nitro
RNENV='"BENCH_RN_MODE":"earlywait"'
EXACT=${EXACT_APP:?path to the Exact ShopBench.app}
UIKIT=${UIKIT_APP:?path to UIKitBench.app}
NITRO=${NITRO_APP:?path to NitroUI.app}
stop() { xcrun devicectl device info processes --device $DEV 2>/dev/null | grep -E "HelloWorld.app|NitroUI.app|UIKitBench.app|ShopBench.app" | while read p r; do timeout 20 xcrun devicectl device process signal --device $DEV --pid $p --signal SIGKILL >/dev/null 2>&1; done; }
launch() { # bid label extra_json seconds
  local envj="{\"BENCH_LABEL\":\"$2\"${3:+,$3}}"
  timeout 40 xcrun devicectl device process launch --device $DEV --terminate-existing --environment-variables "$envj" --json-output $F/l.json $1 > /dev/null 2>&1 || echo "launch failed $2"
  local procid=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["result"]["process"]["processIdentifier"])' $F/l.json 2>/dev/null)
  sleep $4
  [[ -n $procid ]] && timeout 20 xcrun devicectl device process terminate --device $DEV --pid $procid > /dev/null 2>&1
  sleep 1
}
trace() { # name bid xctrace-args...
  local name=$1 bid=$2; shift 2
  xcrun xctrace record --template 'Animation Hitches' --device $DEV --time-limit 6s --output $F/traces/$name.trace "$@" --launch -- $bid > $F/traces/$name.log 2>&1 &
  local tp=$!
  for k in $(seq 1 75); do kill -0 $tp 2>/dev/null || break; sleep 1; done
  if kill -0 $tp 2>/dev/null; then echo "trace $name timed out"; kill -KILL $tp; fi
  sleep 1; pkill -9 -f "Xcode.app.*DTServiceHub"; stop; sleep 2
}
block() { # app-key app-path extra_json
  local key=$1 app=$2 extra=$3
  stop
  if [[ -n $app ]]; then timeout 180 xcrun devicectl device install app --device $DEV $app > /dev/null 2>&1 || echo "install failed $key"; fi
  for i in 1 2; do launch $SLOT warm-$key "$extra" 5; launch dev.launchbench.rn warm-rn "$RNENV" 5; done
  for i in $(seq 1 11); do launch $SLOT q-$key-$i "$extra" 5; launch dev.launchbench.rn q-rn$key-$i "$RNENV" 5; done
  launch $SLOT snap-$key "${extra:+$extra,}\"BENCH_SNAPSHOT\":\"1\"" 7
  for n in commit1 commit2 commit3 final; do
    xcrun devicectl device copy from --device $DEV --domain-type appDataContainer --domain-identifier $SLOT \
      --source Documents/snap-$key-$n.png --destination $F/img/$key-$n.png > /dev/null 2>&1
  done
  local tenv=(); [[ $key == uikitframes ]] && tenv=(--env BENCH_UIKIT_LAYOUT=frames)
  for i in 1 2 3 4; do trace $key-$i $SLOT --env BENCH_LABEL=tq-$key-$i $tenv; done
  xcrun devicectl device copy from --device $DEV --domain-type appDataContainer --domain-identifier $SLOT \
    --source Documents/bench.jsonl --destination $F/$key-probe.jsonl > /dev/null 2>&1 || echo "copy failed $key"
  echo "block $key done $(date +%H:%M)"
}
block exact $EXACT ""
block uikit $UIKIT ""
block uikitframes "" '"BENCH_UIKIT_LAYOUT":"frames"'
block nitro $NITRO ""
for i in 1 2 3 4; do trace rn-$i dev.launchbench.rn --env BENCH_LABEL=tq-rn-$i --env BENCH_RN_MODE=earlywait; done
launch dev.launchbench.rn snap-rn "$RNENV,\"BENCH_SNAPSHOT\":\"1\"" 7
for n in commit1 commit2 commit3 final; do
  xcrun devicectl device copy from --device $DEV --domain-type appDataContainer --domain-identifier dev.launchbench.rn \
    --source Documents/snap-rn-$n.png --destination $F/img/rn-$n.png > /dev/null 2>&1
done
xcrun devicectl device copy from --device $DEV --domain-type appDataContainer --domain-identifier dev.launchbench.rn \
  --source Documents/bench.jsonl --destination $F/rn-probe.jsonl > /dev/null 2>&1 || echo "copy failed rn"
echo "all done $(date +%H:%M)"

#!/bin/bash
# Temporary probe: stack of MATLAB when neither trace nor test moves for 150 s.
out=$1; mode=$2; seen=0
mkdir -p "$out"
while sleep 10; do
  pid=$(pgrep -x MATLAB | head -1); [ -z "$pid" ] && continue
  run=$(find artifacts -name running-test.txt | head -1); [ -z "$run" ] && continue
  if grep -q '^AppPreprocessingTest' "$run"; then seen=1
  elif [ "$mode" = shard ] && [ $seen = 1 ]; then echo "PASSED-CLASS $(date)" > "$out/verdict.txt"; kill -9 "$pid"; exit; fi
  new=$(stat -c %Y "$run" "$out/trace.txt" 2>/dev/null | sort -n | tail -1)
  if [ $(( $(date +%s) - new )) -gt 150 ]; then
    { echo "HUNG $(date)"; cat "$run"; tail -40 "$out/trace.txt"; } > "$out/verdict.txt"
    top -H -b -n 1 -p "$pid" | head -60 > "$out/top.txt"; ps auxww > "$out/ps.txt"
    for k in 1 2; do
      timeout 240 sudo gdb -p "$pid" -batch -ex 'set pagination off' -ex 'thread apply all bt 90' > "$out/stack$k.txt" 2>&1
      sleep 15
    done
    kill -9 "$pid"; exit
  fi
done

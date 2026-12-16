#!/usr/bin/env bash
# Runs two copies of the game against each other over localhost (see
# tests/net_e2e.gd) and checks that both ended up in the same state.
# Extra arguments are passed to both copies, e.g. a bad network:
#   tests/net_e2e.sh --fake-lag=60 --fake-jitter=15 --fake-loss=5
# or the controller test (see tests/net_e2e.gd):
#   tests/net_e2e.sh --pad=host
set -u
cd "$(dirname "$0")/.."
out=$(mktemp -d)
godot --headless --path . --script res://tests/net_e2e.gd -- --role=host "$@" > "$out/host.txt" 2>&1 &
host_pid=$!
# Joining before the host listens fails at once on localhost, so wait for it.
for _ in $(seq 1 60); do
  grep -q "E2E HOSTING" "$out/host.txt" && break
  sleep 0.5
done
godot --headless --path . --script res://tests/net_e2e.gd -- --role=join "$@" > "$out/join.txt" 2>&1
wait $host_pid
grep "E2E STATS" "$out/host.txt" "$out/join.txt" | sed 's/^.*E2E STATS //'
grep -h "SCRIPT ERROR\|E2E TIMEOUT" "$out/host.txt" "$out/join.txt" | head -5
# Controller test (--pad=...): each step's movement, and whether it was right.
grep -h "E2E PAD" "$out/host.txt" "$out/join.txt" | sed 's/^.*E2E PAD /pad: /'
if grep -q "E2E PAD FAIL\|SCRIPT ERROR" "$out/host.txt" "$out/join.txt"; then
  echo "FAIL (logs in $out)"
  exit 1
fi
grep "E2E CHECKSUM" "$out/host.txt" | sort > "$out/host_sums.txt"
grep "E2E CHECKSUM" "$out/join.txt" | sort > "$out/join_sums.txt"
same=$(comm -12 "$out/host_sums.txt" "$out/join_sums.txt" | wc -l)
host_ticks=$(cut -d' ' -f3 "$out/host_sums.txt" | sort)
join_ticks=$(cut -d' ' -f3 "$out/join_sums.txt" | sort)
common=$(comm -12 <(echo "$host_ticks") <(echo "$join_ticks") | grep -c .)
echo "checksums compared: $common, identical: $same"
if [ "$common" -gt 0 ] && [ "$same" -eq "$common" ]; then
  echo "PASS"
  exit 0
fi
echo "FAIL (logs in $out)"
exit 1

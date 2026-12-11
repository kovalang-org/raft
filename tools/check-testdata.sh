#!/usr/bin/env bash
# Check that the scenario files under src/ are byte for byte upstream's (needs tools/fetch-upstream.sh).
# Upstream's root testdata/ lives in src/rafttest/: its test can't sit in the root module (import cycle).
set -euo pipefail
cd "$(dirname "$0")/.."
status=0
while read -r from to; do
  if [ ! -d "$to" ]; then
    echo "not ported yet: $to ($from)"
    continue
  fi
  diff -r "$from" "$to" || status=1
done <<'PAIRS'
upstream/etcd-raft/testdata src/rafttest/testdata
upstream/etcd-raft/confchange/testdata src/confchange/testdata
upstream/etcd-raft/quorum/testdata src/quorum/testdata
PAIRS
exit $status

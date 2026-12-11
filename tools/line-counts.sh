#!/usr/bin/env bash
# Non-blank lines, Go (from each file's `package` line) beside Kova (after its `Ported to Kova` line),
# so neither counts the licence header, per upstream package, as a Markdown table for PORTING.md.
# Go files not ported are left out.
set -euo pipefail
cd "$(dirname "$0")/.."
up=upstream/etcd-raft
not_ported='^(node\.go|doc\.go|state_trace\.go|raftpb/raft_test\.go|node_bench_test\.go|node_util_test\.go|example_test\.go|rafttest/node\.go|rafttest/node_test\.go|rafttest/node_bench_test\.go|rafttest/network\.go|rafttest/network_test\.go|quorum/bench_test\.go)$'

go_lines() { # dir, tests(0|1)
  (cd "$up" && ls "$1"/*.go 2>/dev/null) | sed 's|^\./||' | grep -Ev "$not_ported" |
    { if [ "$2" = 1 ]; then grep '_test\.go$' || true; else grep -v '_test\.go$' || true; fi } |
    { total=0; while read -r f; do
        n=$(awk '/^package /{p=1} p && NF' "$up/$f" | wc -l | tr -d ' '); total=$((total + n)); done; echo "$total"; }
}
kova_body='FNR == 1 { p = !/^\/\/ Copyright / } /^\/\/ Ported to Kova from / { p = 1; next } p && NF'
kova_lines() { # dir, tests(0|1)
  if [ "$2" = 1 ]; then
    find "$1" -maxdepth 1 -name '*.test.kova' -exec awk "$kova_body" {} +
  else
    find "$1" -maxdepth 1 -name '*.kova' ! -name '*.test.kova' -exec awk "$kova_body" {} +
  fi | wc -l | tr -d ' '
}

echo "| Package | Go | Kova | Go tests | Kova tests |"
echo "|---|---:|---:|---:|---:|"
t=(0 0 0 0)
for pkg in quorum raftpb tracker confchange . rafttest; do # PORTING.md's section order
  if [ "$pkg" = . ]; then name=raft; src=src; else name=$pkg; src=src/$pkg; fi
  row=("$(go_lines "$pkg" 0)" "$(kova_lines "$src" 0)" "$(go_lines "$pkg" 1)" "$(kova_lines "$src" 1)")
  for i in 0 1 2 3; do t[i]=$((t[i] + row[i])); done
  echo "| $name | ${row[0]} | ${row[1]} | ${row[2]} | ${row[3]} |"
done
echo "| total | ${t[0]} | ${t[1]} | ${t[2]} | ${t[3]} |"
echo "| datadriven (cockroachdb/datadriven, not upstream) | – | $(kova_lines src/datadriven 0) | – | $(kova_lines src/datadriven 1) |"

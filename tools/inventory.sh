#!/usr/bin/env bash
# Check that upstream is ported whole or listed in PORTING.md (needs tools/fetch-upstream.sh):
# - each non-test `.go` file is named by a Kova file's `Ported to Kova from etcd-io/raft …` comment, or in PORTING.md;
# - each `func Test*`, `Benchmark*`, `Example*` has a Kova test of the same name (or a subtest `Name/…`,
#   `Name: …`) in the module of its Go package, or is listed in PORTING.md.
# "In PORTING.md": the name in backticks; for a function, also its file in backticks not followed by `'s`
# (a file left out whole), or `Benchmark*` for a benchmark.
# Prints a line per item not ported (`listed` or `MISSING`), then the counts; exit 1 on any MISSING.
set -euo pipefail
cd "$(dirname "$0")/.."
up=upstream/etcd-raft
ported=0 listed=0 missing=0

report() { # listed-in-PORTING.md(0|1), what
  if [ "$1" = 0 ]; then listed=$((listed + 1)); echo "listed  $2"; else missing=$((missing + 1)); echo "MISSING $2"; fi
}
in_porting() { grep -qF "\`$1\`" PORTING.md; }

# Read each attribution as one comment, regardless of where Kova wraps it.
headers=$(find src -name '*.kova' -exec awk -v RS='' 'FNR == 1 { gsub(/\n\/\/ /, " "); print }' {} + |
  grep -E 'Ported to Kova from etcd-io/raft .*; modified\.$' | grep -oE '[A-Za-z0-9_./]+\.go' | sort -u)
while read -r path; do
  if grep -qxF "$path" <<<"$headers"; then
    ported=$((ported + 1))
  else
    in_porting "$path" && r=0 || r=1; report $r "$path"
  fi
done < <(cd "$up" && find . -name '*.go' ! -name '*_test.go' | sed 's|^\./||' | sort)

kova_names() { # module dirs → test names, up to the first `/`, `:` or space
  for d in "$@"; do find "$d" -maxdepth 1 -name '*.test.kova'; done |
    xargs grep -hoE '^test "[^"]*"' | sed -E 's/^test "//; s/["/: ].*//' | sort -u
}
while read -r path; do
  case $(dirname "$path") in
    .) names=$(kova_names src src/rafttest) ;; # package raft_test's interaction_test.go → src/rafttest/
    *) names=$(kova_names "src/$(dirname "$path")") ;;
  esac
  for fn in $(grep -oE '^func (Test|Benchmark|Example)[A-Za-z0-9_]*' "$up/$path" | sed 's/^func //'); do
    if grep -qxF "$fn" <<<"$names"; then
      ported=$((ported + 1))
    else
      { in_porting "$fn" || grep -qE "\`$path\`([^']|$)" PORTING.md ||
        { [[ $fn == Benchmark* ]] && in_porting 'Benchmark*'; }; } && r=0 || r=1
      report $r "$path $fn"
    fi
  done
done < <(cd "$up" && find . -name '*_test.go' | sed 's|^\./||' | sort)

echo "ported $ported, listed $listed, missing $missing"
[ "$missing" = 0 ]

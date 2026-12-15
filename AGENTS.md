<!-- ape -->
Private docs + task board: if `ape/` exists, run `ape`, then read `ape/_FRAMEWORK.md` and `ape/PROJECT.md`; they
add to this file, which holds the rules shared with everyone working on the code.
<!-- /ape -->

# raft

A Kova port of [etcd-io/raft](https://github.com/etcd-io/raft) at `2acdff9d79e3`: decision logic only (no network, no disk), with upstream's behaviour, tests and scenario files. Upstream's Go: `tools/fetch-upstream.sh` → `upstream/etcd-raft/` (git-ignored, read-only).

## Build and test

- Kova: `tools/kova` runs `$KOVA`, else `.kova/bin/kova`, which must be the commit in `kova-commit`. Learn it from `tools/kova doc` (start there; `doc <topic>`, `--search <words>`, `--src <name>`), `tools/kova --help` and the compiler's errors (`--apply=<code>` applies a fix).
- From the root: `tools/kova check`, `tools/kova test`, `tools/kova test --release`. Narrow with a path (`src/quorum`, `src/quorum/majority.test.kova`) and `--name='<exact test name>'`.
- Layout: package `raft`; upstream's root package is `src/*.kova`, each Go package a module `src/<pkg>/`, plus `src/datadriven/` (scenario runner). `x.go` → `x.kova`, `x_test.go` → `x.test.kova`, `raft.pb.go` → `raft_pb.kova`.
- Tests keep upstream's names (`test "TestDescribe"`); table cases and `t.Run` subtests loop inside.
- Scenario files: byte copies in the module's `testdata/` (root's in `src/rafttest/testdata/`: a root test can't import `rafttest`); `tools/check-testdata.sh` diffs them with upstream. One test per file, named as Go's subtest (`TestDataDriven/majority_commit`), plus one checking the list matches the directory (`src/quorum/datadriven.test.kova`). A failure shows a diff; stderr ends with the failing directive. `DATADRIVEN_REWRITE=1 tools/kova test …` writes the actual output back.
- `tools/inventory.sh`: every upstream source file, test, benchmark and example is ported (same name, or named in a `Ported to Kova from` line) or listed in `PORTING.md`. `tools/line-counts.sh`: `PORTING.md`'s line-count table.
- Commits: Conventional Commits (`feat(quorum): …`), the why in the body.

## Porting rules

- Behaviour as upstream: every upstream scenario file passes byte for byte; every upstream unit test is ported or listed in `PORTING.md` with why.
- Structure mirrors upstream (a module per Go package, files named after Go's), so the two read side by side.
- Not ported: `node.go`, `rafttest/node.go`, `rafttest/network.go` (the port exposes the `RawNode` API, as raft-rs does), Go benchmarks, the TLA+ spec. Anything else left out → `PORTING.md` with why.
- No dependencies: what upstream imports (protobuf, `cockroachdb/datadriven`) is written here, only as far as needed. Message sizes equal protobuf's encoded sizes: limits and scenario output depend on them.
- A Go shape that doesn't fit Kova → the Kova way, plus a `PORTING.md` line (Go shape → Kova shape).

## Comments

- Public item: a short doc comment in Kova terms (Kova names, `null` not nil, no Go types or code), only if it says more than the name and signature. `kova doc --lint`'s missing-doc warnings aren't a reason.
- Private code and tests: none; upstream's file beside it has the reasoning. Except one line where the code differs from upstream on purpose and would otherwise be "fixed" back; other differences → `PORTING.md`.

## Licence

Apache 2.0 §4(b),(c); `LICENSE` is upstream's, unchanged.
- A file ported from Go starts with that file's header verbatim (`// Copyright <year> The etcd Authors` + the Apache notice), then `//` and `// Ported to Kova from etcd-io/raft <upstream path>; modified.` (`src/quorum/joint.kova`). Several Go files: each distinct copyright line, every path. Go file without a header (`voteresult_string.go`, `raft.pb.go`): the `Ported…` line only.
- A module's overview is its own `//` block after the header, a blank line either side (`src/quorum/quorum.kova`): Kova never reads a block starting `Copyright` as the overview.
- Code following another project's carries its header the same way (`src/datadriven/`: cockroachdb/datadriven); our own code, none.

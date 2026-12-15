<!-- ape -->
Private docs + task board: if `ape/` exists, run `ape`, then read `ape/_FRAMEWORK.md` and `ape/PROJECT.md`; they
add to this file, which holds the rules shared with everyone working on the code.
<!-- /ape -->

# raft

A Kova port of [etcd-io/raft](https://github.com/etcd-io/raft) at `2acdff9d79e3`. It ports the decision logic only (no network, no disk) and keeps upstream's behaviour, tests and scenario files. `tools/fetch-upstream.sh` puts upstream's Go in `upstream/etcd-raft/`, a read-only reference that git ignores.

## Build and test

- `tools/kova` runs `$KOVA`, else `.kova/bin/kova`, which must be the Kova commit in `kova-commit`.
- Learn Kova from `tools/kova doc` (start there; also `doc <topic>`, `doc --search <words>`, `doc --src <name>`), `tools/kova --help` and the compiler's errors. `--apply=<code>` applies a suggested fix.
- Run `tools/kova check`, `tools/kova test` and `tools/kova test --release` from the root. Narrow a run with a path (`src/quorum`, `src/quorum/majority.test.kova`) or `--name='<exact test name>'`.
- Package `raft`. Upstream's root package is `src/*.kova`; each Go package is a module `src/<pkg>/`; `src/datadriven/` runs the scenario files. `x.go` becomes `x.kova`, `x_test.go` becomes `x.test.kova`, `raft.pb.go` becomes `raft_pb.kova`.
- Tests keep upstream's names (`test "TestDescribe"`). Table cases and `t.Run` subtests loop inside the test.
- Scenario files are byte copies in the module's `testdata/`. The root package's live in `src/rafttest/testdata/`, because a root test can't import `rafttest`. `tools/check-testdata.sh` diffs them with upstream.
- Each scenario file has its own test, named like Go's subtest (`TestDataDriven/majority_commit`). One more test checks that list against the directory (see `src/quorum/datadriven.test.kova`). `DATADRIVEN_REWRITE=1 tools/kova test …` writes the actual output back into the files.
- `tools/inventory.sh` checks that every upstream source file, test, benchmark and example is ported or listed in `PORTING.md`. Ported means the same name, or named in a file's `Ported to Kova from` line. `tools/line-counts.sh` prints `PORTING.md`'s line-count table.
- Commits follow Conventional Commits (`feat(quorum): …`), with the why in the body.

## Porting rules

- Behave as upstream does. Every upstream scenario file passes byte for byte. Every upstream unit test is ported, or listed in `PORTING.md` with the reason.
- Mirror upstream's structure (a module per Go package, files named after Go's), so the two read side by side.
- Not ported: `node.go`, `rafttest/node.go`, `rafttest/network.go`, Go benchmarks, the TLA+ spec. The port exposes the `RawNode` API instead, as raft-rs does. Anything else left out goes in `PORTING.md` with the reason.
- No dependencies. Write what upstream imports (protobuf, `cockroachdb/datadriven`) here, only as far as the port needs. Message sizes must equal protobuf's encoded sizes, because limits and scenario output depend on them.
- When a Go shape doesn't fit Kova, write it the Kova way and add a line to `PORTING.md`'s "Go shape → Kova shape".

## Comments

- A public item gets a short doc comment in Kova terms (Kova names, `null` not nil, no Go types or code), only if it says more than the name and signature do. `kova doc --lint`'s missing-doc warnings are not a reason to add one.
- Private code and tests get none; upstream's file beside them has the reasoning. The exception is one line where the code differs from upstream on purpose and would otherwise be "fixed" back. Other differences go in `PORTING.md`.

## Licence

Apache 2.0, §4(b) and §4(c). `LICENSE` is upstream's, unchanged.
- A file ported from Go starts with that file's header verbatim (`// Copyright <year> The etcd Authors` and the Apache notice), then `//`, then `// Ported to Kova from etcd-io/raft <upstream path>; modified.` (see `src/quorum/joint.kova`). A file ported from several Go files keeps each distinct copyright line and names every path. A Go file without a header (`voteresult_string.go`, `raft.pb.go`) gets the `Ported…` line only.
- A module's overview is its own `//` block after the header, with a blank line before and after (see `src/quorum/quorum.kova`). Kova never reads a block that starts with `Copyright` as the overview.
- Code that follows another project's code carries that project's header the same way (`src/datadriven/` follows cockroachdb/datadriven). Our own code has no header.

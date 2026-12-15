<!-- ape -->
Private docs + task board: if `ape/` exists, run `ape`, then read `ape/_FRAMEWORK.md` and `ape/PROJECT.md`; they
add to this file, which holds the rules shared with everyone working on the code.
<!-- /ape -->

# raft

A Kova port of [etcd-io/raft](https://github.com/etcd-io/raft) (Go) to [Kova](https://github.com/kovalang-org/kova): the Raft consensus library under etcd, decision logic only (no network, no disk). It follows upstream commit `2acdff9d79e3` and keeps its behaviour, tests and scenario files.

## Learning Kova

Kova is new; you have not seen it before. Learn it only from:
- `tools/kova --help`, `tools/kova doc` (start there), `tools/kova doc <topic>`, `tools/kova doc --search <words>`, `tools/kova doc --src <name>` for a std function's source;
- the compiler's errors and their fixes (`tools/kova check`, `--apply=<code>`);
- this repository's own code.

Do not read Kova's compiler repository, its design documents, or any other Kova program on this machine, and do not search the web for Kova. The port is a test of whether the docs and errors are enough; when they are not, that is a finding (below), not something to work around by reading elsewhere.

## Build and test

- `tools/fetch-upstream.sh`: the Go source being ported, at `upstream/etcd-raft/` (ignored by git; read-only reference).
- `tools/kova check`, `tools/kova test`, `tools/kova test --release`, from the repository root.
- Layout: package `raft` (`kova.toml`); upstream's root package is the root module (`src/*.kova`), each Go package a module `src/<pkg>/` (`raftpb`, `quorum`, `tracker`, `confchange`, `rafttest`), plus `src/datadriven/` (the scenario runner). Go `x.go` → `x.kova`, `x_test.go` → `x.test.kova` beside it; `raft.pb.go` → `raft_pb.kova`. Every module and its `public` line exist already: no new module, no `kova.toml` edit.
- One module: `tools/kova test src/quorum`. One file: `tools/kova test src/quorum/majority.test.kova`. One test: `tools/kova test src/quorum --name='TestDescribe'` (exact name).
- Test names are upstream's: `test "TestDescribe"` for `func TestDescribe`; table cases and `t.Run` subtests loop inside it.
- Scenario files: copied byte for byte into the module's `testdata/` (root's into `src/rafttest/testdata/`: a root test can't import `rafttest`, import cycle); `tools/check-testdata.sh` diffs them with upstream. One test per file, named as Go's subtest (`TestDataDriven/majority_commit`), plus a test that the list matches the directory: see `src/quorum/datadriven.test.kova`. A handler implements `datadriven::Handler`; `datadriven::run_test` panics at the first mismatch with a diff; a failed test's stderr ends with the directive it failed in. `DATADRIVEN_REWRITE=1 tools/kova test …` writes the files back with the actual output (then `git diff`).
- Completeness: `tools/inventory.sh` checks every upstream test, benchmark, example and source file is ported (same name, or named in a Kova file's `Ported to Kova from` line) or listed in `PORTING.md`; `tools/line-counts.sh` prints `PORTING.md`'s line-count table.
- Commits: Conventional Commits (`feat(quorum): …`, `test(confchange): …`, `fix: …`), the why in the body.

## Porting rules

- Behaviour as upstream: every scenario file under upstream's `testdata/` directories passes byte for byte; every upstream unit test has a ported test or a line in `PORTING.md` saying why not.
- Structure mirrors upstream (a Kova module per Go package, files named after Go's), so a reader can put the two side by side.
- Not ported: `node.go`, `rafttest/node.go`, `rafttest/network.go` (the goroutine-and-`select` wrapper and its test network; the port, like raft-rs, exposes the `RawNode` API), Go benchmarks, and the TLA+ spec. Anything else left out goes in `PORTING.md` with its reason.
- No dependencies: what upstream imports (protobuf, `cockroachdb/datadriven`) is written here, only as far as the port needs (message sizes must equal protobuf's encoded sizes, since limits and scenario output depend on them).
- Where Kova makes a Go shape impossible or awkward, write the Kova way and note the shape in `PORTING.md` (Go shape → Kova shape, one line each).
- Comments: the code is meant to read as clean Kova. A public item gets a short doc comment in Kova terms (its Kova name, `null` not nil, no Go types or Go code), saying only what the name and signature don't (`kova doc --lint`'s missing-doc warnings are not a reason to add one); private code and tests get none (the upstream file beside it has the reasoning). Sole exception: one line where the code differs from upstream on purpose and would otherwise be "fixed" back. Every other difference from upstream goes in `PORTING.md`, not the code. Licence headers and module overviews stay.
- Licence (Apache 2.0 §4(b), §4(c)): a Kova file ported from a Go file, tests included, starts with that file's header verbatim (`// Copyright <year> The etcd Authors` + the Apache 2.0 notice), then `//` and `// Ported to Kova from etcd-io/raft <upstream path>; modified.` (see `src/quorum/joint.kova`). Several Go files in one Kova file: each distinct copyright line, every path. Go file without a header (`voteresult_string.go`, `raft.pb.go`): the `Ported…` line only. In a module's primary file the overview is its own `//` block after the header, a blank line before and after it (`src/quorum/quorum.kova`): Kova never reads a block starting `Copyright` as the overview. Code following another project's code carries its header the same way (`src/datadriven/`: cockroachdb/datadriven); code of our own, none. `LICENSE` is upstream's, unchanged.

## Kova findings

When Kova itself gets in your way, record it as a finding: a compiler crash or abort; an internal error or a "not supported yet" message (exit status 125); a suggested fix that is wrong or doesn't compile; an error that didn't tell you what to do; a doc you looked for and didn't find (what you searched for); a std function you reached for and that is missing; anything that took more than a few tries; and anything that felt wrong, tedious or surprising even though it worked. Then go on: write it another way if you can, else move to the next piece. Don't edit Kova or its std.

# raft

**The Raft consensus library from [etcd-io/raft](https://github.com/etcd-io/raft), ported to [Kova](https://github.com/kovalang-org/kova).**

> [!IMPORTANT]
> This is a port of etcd-io/raft at commit `2acdff9d79e3`, and it doesn't follow later upstream changes. Kova is experimental, so you'll need exactly Kova 0.1.0. Currently, only Linux (`x86-64`, `arm64`) and macOS (Apple silicon) are supported. See [Status](#status).

The port keeps upstream's behaviour and holds itself to upstream's own tests:

1. **Same behaviour**: all 41 of upstream's scenario files pass byte for byte, and 246 of upstream's 261 tests are ported one for one. The other 15 are listed in [PORTING.md](PORTING.md#not-ported) with the reason.
2. **Same scope as raft-rs**: the decision logic only, with no network and no disk, behind the `RawNode` API. Like raft-rs, it leaves out Go's goroutine-based `Node` wrapper.
3. **Same layout**: a Kova module per Go package, and files and tests named after Go's, so you can read the two side by side.
4. **No dependencies**: what upstream imports (protobuf encoding sizes, `cockroachdb/datadriven`) is written here, as far as the port needs.

The port has 6,503 lines of Kova source for upstream's 8,257 lines of Go, and 10,209 lines of tests for 9,713. See [PORTING.md](PORTING.md#line-counts).

## How It Was Written

About 30 Claude Opus 5.5 agents wrote the port in parallel: a writer and a fresh reviewer for each of 15 tasks, one per package or group of test files. They took about 2 hours of wall time, from the first agent's start to the last test ported.

The agents had never seen Kova before. They were told to learn it only from `kova doc`, `kova --help` and the compiler's errors, and not to read Kova's source, design docs or other Kova programs. This was an instruction, not a sandbox.

## Quick Start

You'll need [Kova](https://github.com/kovalang-org/kova) 0.1.0. Install it with:

```sh
curl -fsSL https://raw.githubusercontent.com/kovalang-org/kova/main/install.sh | KOVA_VERSION=0.1.0 sh
```

`tools/kova` runs the `kova` on your `PATH` and refuses any other version; set `KOVA` to a `kova` executable, or link `.kova` to a directory holding `bin/kova`, to use that one instead. From the repository root:

```sh
# Run every test, then again as a release build:
tools/kova test
tools/kova test --release

# Fetch upstream's Go source and check the scenario files are byte copies of it:
tools/fetch-upstream.sh
tools/check-testdata.sh
```

### Use from Kova

From your own Kova package:

```sh
kova add https://github.com/kovalang-org/raft@0.1.0
```

This writes `raft = { git = …, version = "0.1.0", hash = … }` under `[deps]`. To work on raft and your package side by side, add a checkout as a path dependency instead: `kova add ../raft`.

Then `import raft` gives the `RawNode` API, and `import raft::raftpb` its message types.

## Side by Side

Here's how a majority quorum counts votes, in upstream's Go and in the Kova port (comments removed):

```go
func (c MajorityConfig) VoteResult(votes map[uint64]bool) VoteResult {
	if len(c) == 0 {
		return VoteWon
	}

	var votedCnt int
	var missing int
	for id := range c {
		v, ok := votes[id]
		if !ok {
			missing++
			continue
		}
		if v {
			votedCnt++
		}
	}

	q := len(c)/2 + 1
	if votedCnt >= q {
		return VoteWon
	}
	if votedCnt+missing >= q {
		return VotePending
	}
	return VoteLost
}
```

```rust
pub fn (c: MajorityConfig).vote_result(votes: Map<u64, bool>) VoteResult {
    if c.ids.len() == 0 {
        return VoteResult.Won
    }

    var voted_cnt: usize = 0
    var missing: usize = 0
    for id in c.ids.items() {
        let v: ?bool = votes.get(id)
        if v == null {
            missing += 1
            continue
        }
        if v {
            voted_cnt += 1
        }
    }

    let q: usize = c.ids.len() / 2 + 1
    if voted_cnt >= q {
        return VoteResult.Won
    }
    if voted_cnt + missing >= q {
        return VoteResult.Pending
    }
    return VoteResult.Lost
}
```

Go's `(value, ok)` pair becomes an optional (`?bool`), and a map used as a set becomes a struct holding a `Set`. [PORTING.md](PORTING.md#go-shape--kova-shape) lists every change of this kind.

<!-- TODO(v0.1): Benchmarks: the 16-task swarm, Kova vs etcd-io/raft (Go) vs raft-rs (Rust), rerun on Kova v0.1, with the driver in bench/. -->

## Status

- **Complete**: every upstream source file and test is ported or listed. `tools/inventory.sh` checks this.
- **Frozen at upstream `2acdff9d79e3`**: later upstream changes aren't ported.
- **Not used in production**: v0.1.0 is the first release, and Kova itself is experimental.

## Docs

- [PORTING.md](PORTING.md): how Go shapes became Kova shapes, what isn't ported and why, and line counts.
- [AGENTS.md](AGENTS.md): the build, test and porting rules the port follows.
- Upstream's [README](https://github.com/etcd-io/raft/blob/2acdff9d79e3/README.md) and [design.md](https://github.com/etcd-io/raft/blob/2acdff9d79e3/design.md): Raft and the API.

## License

Licensed under [Apache-2.0](LICENSE), upstream's licence. Each ported file keeps its Go file's copyright header and says it was modified. `src/datadriven/` follows [cockroachdb/datadriven](https://github.com/cockroachdb/datadriven), also Apache-2.0.

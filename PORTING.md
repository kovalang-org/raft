# Porting notes

How this port of [etcd-io/raft](https://github.com/etcd-io/raft) at `2acdff9d79e3` differs in shape from the Go. Layout, file names, test names and how to run the tests: `AGENTS.md` "Build and test". Upstream's code is Copyright The etcd Authors under the Apache License 2.0 (`LICENSE`); `src/datadriven/` follows cockroachdb/datadriven v1.0.3, Copyright The Cockroach Authors, same licence; each ported file keeps its Go file's header (`AGENTS.md` "Porting rules").

`tools/inventory.sh` checks that every upstream `.go` file and `Test`/`Benchmark`/`Example` function is ported or listed below; `tools/line-counts.sh` prints the last section's table.

## Go shape → Kova shape

General (every module):

- Exported name → `pub`; unexported → no `pub`. Types keep their names (`mapAckIndexer` → `MapAckIndexer`), functions, methods and fields become snake_case (`CommittedIndex` → `committed_index`).
- `String() string` → `implements std::Format`, so `${x}` prints upstream's text.
- `(T, bool)` → `?T`; `(T, error)` → `T!E`.
- `map[K]struct{}` → `Set<K>`. Go's random map order → Kova's insertion order; output that depends on order sorts, as upstream does.
- A named type with methods over a map or array → a struct holding it (`MajorityConfig map[uint64]struct{}` → `MajorityConfig{ ids: Set<u64> }`).
- A function whose first parameter is the module's own type → a method, which Kova requires (`attach`): `alternativeMajorityCommittedIndex(c, l)` → `c.alternative_majority_committed_index(l)`.
- A named integer type whose only method is `String` → a `type` alias plus a free function (`Index` → `type Index = u64`, `index_string`).
- Typed `iota` constants → an `enum`; its `Format` prints upstream's `String` text. Variant names: each module's section.
- An interface value is only ever a parameter (`l: AckedIndexer`); Kova doesn't store one in a field or local.
- A field beside a method of the same name → the field renamed (each module's section says which): Kova allows only one of the two names.
- A Go closure that changes what it captures, or that Go stores (a field, a list, a test hook) → an iterator, a loop, a named function or an enum of the cases (each module's section says which): a Kova anonymous function is only a call argument and only reads its captures; a stored function is a named one and captures nothing, so what Go's closure kept goes into the struct that calls it.
- `t.Fatalf` / `require.*` → `panic("…")` / `testing::expect_equal`, `testing::expect`. A table test or `t.Run` subtests → a loop inside one test named as the Go function; a case expected to panic (`recover`) → its own `panics` test named as Go's subtest (`TestInflightsFull/always-full`, `TestCommitTo/2`, `TestSlice/#02`).
- `testing/quick` → a loop over `random::PredictableGenerator` with a fixed seed and upstream's `MaxCount`.
- `package raft_test` (`interaction_test.go`, which imports `rafttest`) → `src/rafttest/interaction.test.kova`, one test per scenario file (`TestInteraction/<file>`): a test file's imports count for its module's import cycles.

datadriven (`github.com/cockroachdb/datadriven`):

- `datadriven.Walk(t, "testdata", …)` → one test per file (`TestDataDriven/<file>`) plus one checking that `datadriven::files("testdata", io)` is that list.
- `RunTest(t, path, func(t, d) string)` → `datadriven::run_test(path, mut h, io)`, `h` implementing `datadriven::Handler`; a mismatch panics with a diff.
- Go's unbounded read of the scenario file → `read_all` with a 16 MiB limit (`MAX_FILE_SIZE`; Kova's `read_all` takes one): a larger file fails with `TooLarge`.
- go-difflib's unified diff (mismatch reports of more than five expected lines) → `datadriven::unified_diff`, a longest-common-subsequence line diff in the same format; its hunks can differ where difflib's matcher pairs other lines.
- Its log of the directive a handler panicked or failed in (`recover`) → each directive's `file:line: command` on stderr before it runs; `kova test` shows a failed test's stderr, so the last line names the directive.
- `-rewrite` flag → `DATADRIVEN_REWRITE=1` in the environment (`kova test` passes no flags to tests).
- `arg.Scan(t, i, &v)` → `arg.scan_u64(i)`, `scan_usize`, `scan_i64`, `scan_bool`, `scan_string`; `d.ScanArgs(t, key, &v)` → `d.scan_u64(key)` and the same set; `d.Arg(key)` → `d.arg(key) ?CmdArg`.

quorum:

- `VotePending`, `VoteLost`, `VoteWon` → `VoteResult.Pending`, `.Lost`, `.Won` (the `Vote` prefix only kept Go's package-level names apart).
- `JointConfig [2]MajorityConfig` → struct with `incoming` (`[0]`) and `outgoing` (`[1]`).
- `JointConfig.IDs() map[uint64]struct{}` → `ids() Set<u64>`.
- `CommittedIndex`'s `[7]uint64` stack buffer → `[7]u64` sliced to `n`, a `List` above 7, as upstream.

raftpb:

- Optional proto2 field `*T` → `?T` defaulting to `null`, presence kept (it decides the encoded size); `new(x)`, `X.Enum()` → the value itself: `Message{ to: 2, type: MessageType.MsgApp, … }`.
- Optional bytes `[]byte` (nil = unset) → `?List<u8>`.
- `GetX()` of a scalar, enum or bytes field → `get_x()` (its zero value when unset; bytes as `[]u8`); of a repeated or message field → the field.
- Repeated field → `List<T>`, which can't have a default, so a literal names it; Go's zero value `T{}` → `T.new()` for a type with one (`Message`, `ConfState`, `ConfChangeV2`, `Snapshot`, `SnapshotMetadata`), else `T{ .. }`.
- `Snapshot.Metadata`, `SnapshotMetadata.ConfState` `*T` → `T`, always set (upstream's `Ensure*` make them non-nil before use), so `s.GetMetadata().GetIndex()` → `s.metadata.get_index()`; `Message.Snapshot` stays `?Snapshot`.
- `EntryType`, `ConfChangeType`, `ConfChangeTransition` variants drop the prefix naming their type (`EntryNormal` → `EntryType.Normal`, `ConfChangeAddNode` → `ConfChangeType.AddNode`, `ConfChangeTransitionAuto` → `ConfChangeTransition.Auto`); `MessageType` keeps `Msg` (`MessageType.MsgApp`), the names Raft's logs and docs use. `${x}` prints Go's `String` (`EntryNormal`). `raftpb/alias.go` (short names for the generated `EntryType_EntryNormal`, `MessageType_MsgApp`, …) → these variants.
- A message's `String()` (protobuf text format, with random spaces) → Kova's literal form; no scenario prints one.
- `ConfChangeI` (an interface upstream keeps in locals and fields) → `enum ConfChangeI { V1{ cc }, V2{ cc } }`; `AsV2()` → `as_v2()` (a copy), `AsV1() (*ConfChange, bool)` → `as_v1() ?ConfChange`; `ConfChange.as_v2()` as upstream; `ConfChangeV2`'s identity `AsV2`, `AsV1` → none.
- `EnterJoint() (autoLeave, ok bool)` → `enter_joint() ?bool` (null: no joint consensus); its panic on an unknown transition, and `ConfChangesToString`'s `unknown` for an unknown type → none (closed enums).
- `ConfChangesFromString`'s `error` → `ConfChangesError`, formatting as Go's text.
- `strconv.ParseUint(num)` → `u64.parse(num)` and a check for a leading `-`: `u64.parse` takes `-0`, which Go refuses.
- `Equivalent(cs2) error` → `equivalent(cs2) !NotEquivalent`; its message shows Kova's literal form where Go's `%+#v`; its nil-input error → none (no nil).
- `EnsureX(x *T) *T` (fills nil fields in place) → `ensure_x(own ?T) T`: `EnsureSnapshot(nil)` → `ensure_snapshot(null)`.
- An enum's protobuf number, `int32(t)` / `EntryType(n)` → `t.number() i32` / `EntryType.from_number(n) ?EntryType` (null: a number raft.proto doesn't name); a Kova enum doesn't convert to a number.
- `proto.Size(ent)` (`int`) → `ent.size() u64`: every caller converts it to `uint64`.
- The protobuf runtime (`google.golang.org/protobuf/proto`) → `proto.kova`, the wire format as far as raft uses it: `Entry.size()`, and `marshal()` / `T.unmarshal(data)` of `ConfChange`, `ConfChangeSingle`, `ConfChangeV2`, the only messages raft sizes or encodes. Not written: the other messages' sizes and codecs (only `rafttest/network.go`, not ported, encodes a `Message`), packed repeated fields (none in these messages), text format, reflection.
- `proto.Marshal(cc) ([]byte, error)` → `cc.marshal() List<u8>`: Go's fails only on an unset required field or a string that isn't UTF-8, and these messages have neither.
- `proto.Unmarshal(data, cc) error` → `ConfChange.unmarshal(data) ConfChange!UnmarshalError`; its variants `Truncated`, `VarintOverflow`, `BadTag` all format as Go's one text.
- Unknown fields, kept by Go's `Unmarshal` for `Marshal` to write back → skipped: raft decodes only conf changes it encoded.
- An enum number raft.proto doesn't name, stored by Go (protobuf-go treats proto2 enums as open) → the field left as it was, protobuf's closed-enum rule: a Kova enum can't hold the number.
- Unknown groups, skipped by Go recursively up to 10000 levels (deeper: an error) → skipped with a list of open groups, no depth limit; field numbers inside one run to 2^31-1, as Go's `protowire.ConsumeTag`, past the 2^29-1 of a message's own fields.
- `MarshalConfChange(c) (EntryType, []byte, error)` → `marshal_conf_change(c: ?ConfChangeI) Entry`, only `type` and `data` set, the entry every caller builds from the pair; no error, as `marshal()`.
- `TestLeaveJoint`'s reflection on `ConfChangeV2`'s field count → its literals give every field, so a new field fails to compile.

tracker:

- `StateProbe`, `StateReplicate`, `StateSnapshot` → `StateType.Probe`, `.Replicate`, `.Snapshot`; `${st}` prints Go's names.
- `Progress.Match` → `matched` (`match` is a reserved word).
- Fields `Inflights.count`, `Progress.sentCommit` (beside methods `Count()`, `SentCommit(c)`) → `n`, `sent_commit_index`.
- `Progress.sentCommit` (unexported) → `pub sent_commit_index`: a literal in another module needs every field visible, even one `..` fills, and confchange and raft write `Progress` literals.
- `Progress.Inflights *Inflights` → `inflights: Inflights`, owned; `Inflights.Clone()` → the generated `.clone()`; a test's nil `Inflights` → `Inflights.new(…)`.
- `NewInflights`, `MakeProgressTracker` → `Inflights.new`, `ProgressTracker.new`; `int` sizes and counts → `usize`.
- `ProgressMap map[uint64]*Progress` → `type ProgressMap = Map<u64, Progress>`: values, changed in place through `->at(id)`, `->get(id)`; its `String` → `progress_map_string(m)` (`${m}` prints Kova's `Map` text instead).
- `Config.Learners`, `LearnersNext` (`map[uint64]struct{}`, nil when empty) → `Set<u64>`, so `Config`'s text shows them when non-empty; `Config{}` → `Config.new()`.
- `Config.Clone()` (copies all but `AutoLeave`) → the generated `.clone()`, which copies it too; the callers that rely on Go's clear it after cloning: confchange's `checkAndCopy` (so a non-joint config with `AutoLeave` set is cleared, not refused) and `getStatus` (Go's `Status.Config` never shows it).
- `ProgressTracker` embeds `Config` → field `config`: `p.Voters` → `p.config.voters`.
- `Visit(func(id, pr))` → `visit() List<u64>`, the IDs sorted: `for id in trk.visit() { let pr: mut Progress = mut trk.progress->at(id) … }`. Upstream's callbacks change the progress and the rest of the raft state, which neither a callback nor an iterator over the tracker (holds it while the loop runs) can. Go's stack buffer for up to 7 IDs → a `List`.
- `TallyVotes() (granted, rejected int, _ VoteResult)` → `tally_votes() Tally`, a struct of the three.
- `pr.Next-1` → `pr.next -% 1`: Go wraps, and `TestProgressMaybeDecr` has `Next` 0.
- `IsPaused`'s and `SentEntries`' panic on a state outside the enum → none (closed enum); `SentEntries` in `StateSnapshot` still panics.

confchange:

- `Changer.Tracker` (a `ProgressTracker` value whose maps Go shares with the caller's) → `tracker: tracker::ProgressTracker`, owned: the caller passes a copy (`r.trk.clone()`) or moves its own in. `LastIndex` → `last_index`.
- `(tracker.Config, tracker.ProgressMap, error)` results → `Changed!ChangeError`, `Changed{ config, progress }`; `c.err(err)` → `return err`.
- `errors.New`, `fmt.Errorf` → `enum ChangeError`, formatting as Go's text; `unexpected conf type %d` → none (closed enum).
- `checkInvariants`' "must be nil when not joint": for `Voters[1]` → none (not joint means it is empty, and a `Set` has no nil); for `LearnersNext` → non-empty. `nilAwareAdd`, `nilAwareDelete` → `Set.add`, `.remove`.
- `incoming(voters)`, `outgoing(voters)`, `outgoingPtr(&voters)` → `voters.incoming.ids`, `voters.outgoing.ids`.
- `makeLearner` keeps its `*Progress` across `remove` (which may delete it) and puts it back → a clone put back. `c.remove` (reads nothing of `c`) → `remove(cfg, trk, id)`.
- `Restore(chg, cs)`, `chain(chg, ops...)` → `(own chg).restore(cs)`, `(own chg).chain(ops)`. Its `ops []func(Changer) (…)`, closures over `cc` and `incoming` → `List<Op>`, `enum Op { Simple{ cc }, EnterJoint{ auto_leave, ccs } }`. `toConfChangeSingle`'s `(out, in)` → `Singles{ outgoing, incoming }`.
- Variadic `ccs ...*pb.ConfChangeSingle` → `ccs: []raftpb::ConfChangeSingle`; `c.Simple(cc)` → `c.simple([cc])`.
- `TestConfChangeDataDriven`'s own token parser → `raftpb::conf_changes_from_string` (the same code, the same messages); its `defer c.LastIndex++` → `handle` increments after `run`.
- `TestConfChangeQuick`'s `quick.CheckEqual` of two `*Changer`s → their config and progress compared (`ProgressTracker` has no `==`; the rest is equal by construction); its `t.Log` of the first five runs → none.
- Test generators `confChanges`, `initialChanges`, `rndConfChange` (`Generate` methods) and `genCC(num, id, typ)` (closures over `rand`) → `gen_conf_changes(rng)`, `gen_initial_changes(rng)`, `gen_conf_state(rng)`, `gen_cc(rng, n, initial)`; `wrapper(runWithSimple)`, `wrapper(runWithJoint)` → `run_quick(setup, ccs, with_joint)`, panicking on an error; `TestRestore`'s `f` → `check_restore(cs)`.

raft (root):

- `None`, `LocalAppendThread`, `LocalApplyThread` → `NONE`, `LOCAL_APPEND_THREAD`, `LOCAL_APPLY_THREAD` (Kova's case for constants).
- `StateFollower`, `StateCandidate`, `StateLeader`, `StatePreCandidate` → `StateType.Follower`, `.Candidate`, `.Leader`, `.PreCandidate`; `${st}` prints Go's `StateFollower`. `MarshalJSON` → `st.marshal_json() String`.
- `isLocalMsg`, `isResponseMsg` (arrays indexed by message type) → a `match` in `is_local_msg`, `is_response_msg`; `isMsgInArray`'s bounds check → the `_` arm.
- `DescribeSoftState(ss)`, `DescribeReady(rd, f)` → `ss.describe()`, `rd.describe(f)` (`attach`); the other `Describe*` stay free functions (`describe_message(m, f)`), their first parameter a `raftpb` type.
- `EntryFormatter` (nil: `%q`) → `type EntryFormatter = fn([]u8) String`, taken as `?EntryFormatter` (null: `%q`).
- `fmt.Sprintf("%q", data)` → `quote(data)`, Go's `strconv.Quote` text. It escapes every assigned code point Go's `unicode.IsPrint` (Unicode 15.0) refuses: C1 controls, separators other than `' '`, format characters, private use; unassigned ones, which Go escapes too, print as they are (std has no Unicode category lookup).
- `DescribeSnapshot(nil)`, `DescribeConfState(nil)` → none: they take values; `Snapshot.new()`, `ConfState.new()` describe the same.
- `DescribeReady`'s `ReadStates %v` → Go's `%v` text written out: `ReadStates [{3 [97 98]} {4 []}]`.
- `Ready`'s embedded `*SoftState`, `*pb.HardState` → fields `soft_state: ?SoftState`, `hard_state: ?HardState` (no promoted `rd.Lead`, `rd.Term`); `Snapshot *pb.Snapshot` → `?Snapshot`; `Ready{}` → `Ready.new()`. `SoftState.equal` → `==`.
- `IsEmptyHardState(*pb.HardState)`, `IsEmptySnap(*pb.Snapshot)` → take `?HardState`, `?Snapshot`, null being empty; `emptyState` → a `HardState{ .. }` literal.
- `Logger` (interface) + `DefaultLogger` (stderr) + `SetLogger`/`getLogger`/`discardLogger` (globals) → one struct `Logger` that keeps lines (`LogLine{ level, text }`) at or above its `level` for the application to `take()` and print with its own `io`: Kova has no ambient I/O and no mutable globals. No user-supplied logger type: it couldn't print either (a capability can't be a field), and a `LogLine` carries what any output format needs (DefaultLogger's `INFO: …`, rafttest's `INFO …` drained into the scenario output after each call into a node). `Logger.new()` keeps Info and up (DefaultLogger), `Logger.discard()` nothing; `EnableDebug` → `enable_debug()`; `EnableTimestamps` → none (the application stamps what it prints).
- `Debug`/`Debugf`, `Info`/`Infof`, `Warning`/`Warningf`, `Error`/`Errorf` → `debug(text)`, `info`, `warning`, `error`, the text built by interpolation; `Panic`/`Panicf`, `Fatal`/`Fatalf` and `getLogger().Panicf` → `panic("…")` at the call site, so `assertConfStatesEquivalent(l, cs1, cs2)` takes no Logger (a panic can't be caught, so a line logged first would never be read).
- `raftLog.logger`, `unstable.logger` (one shared pointer) → no field: the raft node owns the Logger, and the methods that log take it last (`l->append(ents, mut logger)`, `stable_to`, `maybe_append`, `find_conflict`, `restore`, unstable's `stable_to`, `truncate_and_append`); `newLog(storage, logger)` → `new_log(own storage)`.
- `Storage` interface (shared by pointer between the application and raft) → `interface Storage`, and `raftLog` → `RaftLog<S: Storage>`, which owns its storage (`l.storage->append(…)`): an interface value can't be a field.
- `ErrCompacted`, `ErrSnapOutOfDate`, `ErrUnavailable`, `ErrSnapshotTemporarilyUnavailable` → `StorageError.Compacted`, `.SnapOutOfDate`, `.Unavailable`, `.SnapshotTemporarilyUnavailable`, formatting as Go's text; a Storage returns only these (upstream panics on any other error).
- `InitialState() (*HardState, *ConfState, error)` → `initial_state() InitialState!StorageError`, a struct of both; nil HardState → one with every field unset.
- `Entries` returns `[]*pb.Entry` the caller may append to → an owned `List<Entry>`; `MemoryStorage`'s mutex, full slice expressions and `callStats` (read only by benchmarks) → none. `NewMemoryStorage()` → `MemoryStorage.new()`; its private `lastIndex()`/`firstIndex()` → `last_log_index()`/`first_log_index()`, its `snapshot` field → `snap`.
- `CreateSnapshot(i, cs *ConfState, data []byte)` → `create_snapshot(i, cs: ?ConfState, data: own ?List<u8>)`; `ApplySnapshot(snap)` → `apply_snapshot(snap)` (copies it).
- `entryID`, `logSlice`, `unstable`, `raftLog` → `EntryId` (Kova's naming: no two capitals in a row), `LogSlice`, `Unstable`, `RaftLog`; `pbEntryID(e)` → `pb_entry_id(e)`; `valid() error` → `valid() !LogSliceError`, formatting as Go's text.
- `%+v` of an `entryID` in those texts → `EntryId`'s `Format`, the same `{term:1 index:2}`.
- `entryEncodingSize`, `entryPayloadSize` → type aliases of `u64`; `noLimit` (raft.go) → `NO_LIMIT` in `log.kova`.
- `maybeTerm`, `maybeFirstIndex`, `maybeLastIndex`, `maybeAppend` `(T, bool)` → `?T`; `findConflictByTerm(index, term) (uint64, uint64)` → an `EntryId`; `zeroTermOnOutOfBounds(l.term(i))` → `zero_term_on_out_of_bounds(i)` (a `T!E` can't be a parameter).
- Entry slices shared between the log, its callers and messages → copies where a list is kept (`append` and `truncate_and_append` take `[]Entry` and copy it); views where upstream returns a sub-slice to read (`next_unstable_ents`, `unstable.slice`, `limit_size`). `shrinkEntriesArray`, `extend` (Go allocation tuning) → none: `drop_first`, `append`.
- `nextSnapshot`, `snapshot()` return a clone, as upstream's `proto.Clone`; `nextEntries`' nil vs empty → empty.
- `scan(lo, hi, pageSize, func([]*pb.Entry) error) error` → `iterator scan(lo, hi, page_size)` yielding each page (the only caller's callback changes its locals). Its `errBreak` → `break`; its errors (which that caller turns into a panic) → a panic.
- `allEntries`' retry after a racing compaction → none (no concurrent compaction): any error panics.
- Test helper `index(i).terms(…)`, `termRange` → `from_index(i).terms([…])`, `term_range` (a test helper's name can't also name a local in the module's test files, and `index` names many).
- `raft` → `Raft<S: Storage>`, generic as the log it owns; `newRaft(c)` → `Raft<S>.new(own c)` (`attach` would make a function taking the config first a method of the config). Tests reach the storage, which Go shares with the node, as `r.raft_log.storage`.
- `Config.Storage` → `storage: S`, moved into the node; `validate()`'s nil-storage check → none. `Config.Logger` (nil: the default) → `logger: ?Logger` (null: `Logger.new()`), the node's from then on. `ElectionTick`, `HeartbeatTick`, `MaxInflightMsgs` (`int`) → `i64`. `TraceLogger` → none (the tracer isn't ported).
- `globalRand` (a process-wide cryptographic source) → the node's own `random::PredictableGenerator`, seeded by the new `Config.seed` xor the node's ID: Kova has no ambient randomness. An application wanting upstream's unpredictability passes `random::seed(io)`.
- `ErrProposalDropped` → `StepError.ProposalDropped`; `validate()`'s errors → `ConfigError`, formatting as Go's text.
- `ReadOnlySafe`, `ReadOnlyLeaseBased` → `ReadOnlyOption.Safe`, `.LeaseBased`; `CampaignType` (a string) → an enum, `[]byte(campaignTransfer)` → `CAMPAIGN_TRANSFER`; `numStates` (a loop bound) → `ALL_STATES`.
- `r.step`, `r.tick` (function fields set per role) → `step_fn`, `tick_fn`, called through `r->step(m)`, `r->tick()`; `stepLeader(r, m)`, … → `r->step_leader(m)`, … (`attach`); `stepFunc` → the function type written out (a type alias takes no type parameters).
- `Step(m *pb.Message)` → `step(m: raftpb::Message)`, reading `m`; where Go changes it (stepLeader blanking a refused conf change, stepFollower setting `To` to forward) → a copy.
- `pr := r.trk.Progress[id]` kept across calls that send or change the node → fetched again after them (a writable view into the tracker blocks other calls on the node); `maybeSendSnapshot(to, pr)` → `maybe_send_snapshot(to)`; stepLeader's `MsgAppResp` case → `handle_append_response(m)`, which returns where Go's nested `if`s end.
- Messages kept by the node (`pendingReadIndexMessages`, read-only requests) → copies of the stepped message.
- stepLeader's inline decoding of a conf-change entry → `decode_conf_change(e) ?ConfChangeI` (null: a normal entry); the messages the node steps to itself (`&pb.Message{From: r.id, Type: pb.MsgHup}`, …) → `r.local_msg(t)`.
- `hasLeader` (called only by node.go) → none. `confChangeToMsg` (node.go, not ported otherwise) → `conf_change_to_msg(c)` in `node.kova`, without the error (see `marshal_conf_change`).
- restore's `%v` / `%+v` of a `ConfState` (in a warning and a panic, never in a scenario) → `describe_conf_state(cs)`.
- `readOnly` (by pointer) → `ReadOnly`, a field of the node; `readIndexRequest` pointers → values moved out of `unconfirmed_reads` by `maybe_advance`; `heartbeatCtx`'s nil → null; `AckedIndex` → `acked_index` (`implements quorum::AckedIndexer`).
- `getStatus(r)`, `getBasicStatus(r)`, `getProgressCopy(r)` → `r.get_status()`, … (`attach`). `Status` embeds `BasicStatus`, which embeds `*pb.HardState` and `SoftState` → fields `basic`, `hard_state`, `soft_state` (`s.Term` → `s.basic.hard_state.get_term()`). `String`/`MarshalJSON` → `Format` / `marshal_json()`, its progress in ID order (Go's map order is random).
- `state_trace_nop.go` → its `STATE_TRACE_DEPLOYED`; the hooks it makes no-ops (`traceInitState`, `traceSendMessage`, …) → none.
- Test `stateMachine` interface (`*raft`, `*blackHole`) → `enum StateMachine { Node{ r }, BlackHole }`; `newNetwork(nil, nopStepper, a)` → `new_network(own List<?StateMachine>)` (null: a new node); `nt.peers[id].(*raft)` → `nt.raft(id)`, `nt->raft_mut(id)`; `nt.storage[id]` → that node's own storage. A node the test also keeps (Go shares the pointer) is moved into the network and reached through it.
- Test `configFunc func(*Config)` → `?fn(mut Config<MemoryStorage>)`; `msgHook` → `?fn(raftpb::Message) bool`; `withPeers(…)`, `withLearners(…)` (closures) → `with_peers([…])` values of `TestMemoryStorageOption`; the network's `rand.Float64()` → its own `PredictableGenerator`; `nt.t = t` (logs each message) → none.
- Test `nextEnts(r, s)` → `next_ents(mut r)` (`s` is `r`'s storage); `fakeStep`, which sets a captured flag → `fake_step`, which panics. A `msgHook` closure keeping the messages it drops (`TestLeaderTransferAfterSnapshot`, `TestReadOnlyDuplicateRequest`) → a named function, and the network keeps what its hook dropped in `hook_dropped`.
- Test `requireEqualEntries`, `assertEqualMessages` (`proto.Equal`, field values and presence) → `==`, `testing::expect_equal`: Kova's generated equality compares the same. `sort.Sort(messageSlice(msgs))` → `msgs->sort_by(message_less)`; `commitNoopEntry(r, s)` → `commit_noop_entry(mut r)` (`s` is `r`'s storage).
- Test bodies shared by an enum's cases, `testNonleaderStartElection(t, StateFollower)` → `StateType.Follower.test_nonleader_start_election()` (`attach`). `SetLogger(discardLogger)` around a test → the node's `Config.logger = Logger.discard()`. A `map[uint64]bool` of votes → a `List` of `Vote{ id, granted }` (Go's map order is random, so the order doesn't matter).
- Test `diffu(a, b)` (`diff -u` on two temp files) → the same name over `datadriven::unified_diff`, no process or file; `ltoa(l)` → `l.ltoa()`, each entry in Kova's literal form (`${e:?}`) where Go prints protobuf text: both show which optional fields are set. The `for i, p := range tt.peers { … diffu(base, ltoa(sm.raftLog)) … }` loops → `nt.check_logs(base, ctx)`.
- Test closures called in place → named functions: `ackAndVerify` → `ack_and_verify(mut r, …)`, `proposeConfChangeAndApply` → `propose_conf_change_and_apply(mut raw_node, cc)`, `TestRawNodeStart`'s `bootstrap` (over an `appenderStorage` interface) → `storage->bootstrap_storage(cs)` on the `MemoryStorage`.
- `TestNextCommittedEnts`' table (the cases of `TestHasNextCommittedEnts`) → those cases (`committed_ents_cases()`, `build_log`) and an array of its `wents`, in order. `TestRawNodeStatus`' nil `Progress` → an empty map.
- Tests the port adds, named after what they check (not `Test…`): `logger.test.kova`, `status.test.kova` (`Status`'s text as MarshalJSON's), `LogSliceError`'s text, the log accessors raft and RawNode use, the leader leaving an auto-leave joint config on apply, RawNode's report and transfer methods, `tick_quiesced`, `with_progress`, async storage writes (the first Readys of `async_storage_writes.txt`), and `util.test.kova`'s describe and `quote` tests (shapes the scenario files print, expected text from those files or Go's output).
- `TestProposal`'s `recover` → none: no case panics any more (a candidate drops a proposal with `ErrProposalDropped`, which the test network ignores).
- `TestRemoveNode`'s and `TestRemoveLearner`'s `recover` of the final panic (removing the last voter) → the whole test `panics "removed all voters"`: an earlier failed assertion panics with another message, which fails it.
- Tests that keep `n1, n2, n3` after `newNetwork(n1, n2, n3)` → `nt.raft(id)`; their repeated per-node state and term checks → `nt.expect_states([…])`, `nt.expect_terms([…])`; their shared setup (three followers at term 1, CheckQuorum, PreVote) → `followers_network(check_quorum, pre_vote)`.
- `RawNode` → `RawNode<S: Storage>`, owning the node and so its storage: `NewRawNode(c) (*RawNode, error)` → `RawNode<S>.new(own c)` (Go's error is always nil; an invalid config panics, as newRaft). The storage Go shares with the application → `rn->storage()`, a writable view (`rn->storage()->append(rd.entries)`); the node's logger → `rn->logger()` (`->take()` its lines).
- `ErrStepLocalMsg`, `ErrStepPeerNotFound` → `StepError.StepLocalMsg`, `.StepPeerNotFound`. Methods with no error result (`ReportUnreachable`, `TransferLeader`, …) drop the step's error, as Go's `_ =`.
- `Ready` shares `r.msgs`, the unstable entries and the read states with the node until `acceptReady` drops them → copies: `readyWithoutAccept` stays read-only, `Ready()` then clears the node's.
- `Advance(_ Ready)` (the parameter unused, kept for compatibility) → `advance()`.
- `Propose(data []byte)`, `ReadIndex(rctx []byte)` → `propose(data: ?[]u8)`, `read_index(rctx: ?[]u8)` (null: the entry's data unset, as Go's nil); `ProposeConfChange(cc)` → `propose_conf_change(cc: ?ConfChangeI)` (null: leave a joint config, as `conf_change_to_msg`).
- `MustSync(st, prevst *HardState, n int)` → `must_sync(st, prevst: HardState, entsnum: usize)`; `needStorageAppendMsg(r, rd)`, `newStorageAppendMsg(r, rd)`, … → `r.need_storage_append_msg(rd)`, … (`attach`); `needStorageApplyMsg(rd)` → `rd.need_storage_apply_msg()`.
- `WithProgress(func(id, typ, pr))` → `iterator with_progress()` yielding `ProgressVisit{ id, type, progress }`, in ID order; the progress a clone with its `Inflights` (not nullable) kept. `ProgressTypePeer`, `ProgressTypeLearner` → `ProgressType.Peer`, `.Learner`; `SnapshotFinish`, `SnapshotFailure` → `SnapshotStatus.Finish`, `.Failure`; `Peer{ID, Context}` → `Peer{ id, context: ?List<u8> }`.
- Test-only `SetRandomizedElectionTimeout(rn, v)` (raft_test.go, used by the interaction tests) → `rn->set_randomized_election_timeout(v)`, public: rafttest is another module and can't see the root's tests.
- `Bootstrap(peers) error` → `bootstrap(peers: []Peer) !BootstrapError`, `.NoPeers`, `.NonemptyStorage`, `.Storage{ err }`, formatting as Go's text; `proto.Marshal`'s error → none. Upstream has no test of its own; `bootstrap.test.kova` checks the Readys node_test's `TestNodeStart` expects from it.
- Test `TestRawNodeStep`'s loop over `pb.MessageType_name` → over `MessageType.from_number(i)`; `TestRawNodeReadIndex`'s `appendStep`, which appends to a captured slice → `append_step`, which pushes onto the node's own `msgs`.
- `rawNodeAdapter` (rawnode_test.go's compile-time check that RawNode has most of Node's methods) → none: no Node.
- node_test.go's cases that test raft or RawNode rather than the goroutine wrapper → `node.test.kova`, names kept, a RawNode the test drives (`ready()`/`advance()`, `step` for the async threads' responses) in place of the Node and its channels; `TestNodeProposeWaitDropped`'s wait for the dropped proposal → the error `propose` returns. The rest: "Not ported".
- Test `ignoreSizeHintMemStorage` (embeds `*MemoryStorage`, overrides `Entries`) → `IgnoreSizeHintMemStorage{ ms }` implementing `Storage`, the other methods delegating to `ms`.
- `TestAppendPagination`'s `msgHook`, which sets a captured `seenFullMessage` → `nt->send_paginated(msgs, max)`, the network's send loop checking each `MsgApp` and returning whether one was over half the limit.
- `TestNodePropose`'s and `TestNodeProposeConfig`'s `appendStep`, set before the leader's last `Advance` and skipping the `MsgAppResp` it steps → `append_step`, set after it. `TestNodeProposeWaitDropped`'s `dropStep`, matching `m.String()` → matching the proposal's entry data; `TestIsHardStateEqual`'s `nil` → `HardState{ .. }` (`is_hard_state_equal` takes values); `t.Log(DescribeReady(…))` → none.

rafttest:

- `InteractionOpts` → none: `OnConfig` has no caller upstream, and `SetRandomizedElectionTimeout` is `rn->set_randomized_election_timeout`, public; `NewInteractionEnv(opts)` → `InteractionEnv.new()`.
- `RedirectLogger` (the nodes' `raft.Logger`, writing into the output as they log) → `RedirectLogger{ builder, lvl }`, the output only: each node logs into its own `raft::Logger` (Debug and up) and the env moves those lines into the output, filtered by `lvl`, before each write and at the end of each command (`flush_logs`). One node runs at a time, so upstream's order holds. `Lvl int` → `raft::LogLevel`.
- `RedirectLogger`'s embedded `strings.Builder`, its `Write`/`WriteByte`/`WriteRune`/`WriteString` silenced under `NONE` → the field `builder` and `write_string`, the one write the env uses.
- `raftConfigStub()`, which leaves `Storage` unset → `raft_config_stub()` with an empty `SnapOverrideStorage` that `add_nodes` replaces: a `Config`'s storage can't be absent.
- `withIndent(func())` → `begin_indent()` / `end_indent(orig)` around the call; errors are returned after `end_indent`.
- `Node` (embedding `*RawNode` and `Storage`, holding `*Config` and `History`) → `Node{ raw_node, id, election_tick, heartbeat_tick, async_storage_writes, append_work, apply_work }`: the config moves into the node, so the fields the env reads are copied out; the storage is `raw_node->storage()`.
- `Storage` (interface) + `snapOverrideStorage` (its `Snapshot` a closure over the node's `History`) → `SnapOverrideStorage{ storage: MemoryStorage, history }`, implementing `raft::Storage` (its `snapshot()` the last of `history`) plus `set_hard_state`, `apply_snapshot`, `compact`, `append`.
- `add-nodes content=…` → the snapshot's data, as its doc says; Go's `arg.Scan` can't fill a `[]byte`, so there it fails the test (no scenario uses it).
- Handlers' `error` → `!EnvError{ text }`, the text Go prints; `t.Fatal` on bad arguments → `panic`. `stabilize log-level=…`'s `defer` → the old level restored on every path out.
- Handlers and methods whose `error` is always `nil` (`Status`, `Tick`, `transferLeadership`, the handlers of `deliver-msgs`, `forget-leader`, `raft-state`, `set-randomized-election-timeout`) → no error.
- `splitMsgs(msgs, to, typ, drop) (toMsgs, rmdr)` → `env->split_msgs(to, typ, drop)`, moving the matches out of `env.messages`; stabilize's peek → `split_msgs_takes(msg, …)` over `env.messages`. Message type `-1` (all) → `null`; `MessageType_value[s]` → `message_type_value(s)`.

## Not ported

- `node.go`, `rafttest/node.go`, `rafttest/network.go`: the goroutine wrapper and its test network; the API is `RawNode`, as in raft-rs. `node.go`'s types the rest uses (`SoftState`, `Ready`, `Peer`, `SnapshotStatus`, `IsEmptyHardState`, `IsEmptySnap`) are in `src/node.kova`.
- `node_test.go`'s Node-only cases: `TestNodeStep`, `TestNodeStepUnblock`, `TestBlockProposal`, `TestNodeStop` (channels, contexts, `Stop`), `TestNodeAdvance` (Node holds the next Ready until `Advance`; RawNode has no such check, as upstream's comment above `TestRawNodeStatus` says); and those a RawNode test already checks: `TestNodeStart` (`bootstrap.test.kova`), `TestNodeRestart`, `TestNodeRestartFromSnapshot`, `TestNodeProposeAddDuplicateNode` (their `TestRawNode…` twins).
- `node_util_test.go`: the Node test harness (a Logger over `testing.T`, `newNodeTestHarness`).
- `rafttest/node_test.go`, `rafttest/network_test.go`: tests of rafttest's Node network.
- `example_test.go`: `ExampleNode`, Node's Ready-channel loop (compiled, never run: no `Output:`).
- Go benchmarks: `node_bench_test.go`, `quorum/bench_test.go`, `rafttest/node_bench_test.go`, the `Benchmark*` functions in other test files.
- The TLA+ spec (`tla/`) and its tracer (`state_trace.go`, built `with_tla`).
- `doc.go`: the package guide, written around `Node`; `src/raft.kova`'s module doc points to it.
- `tools/mod/libs.go`, `tools/mod/tools.go`: Go build-tool dependencies.
- datadriven: `subtest` directives (a clear panic), `Retry`, `MaybeScanArgs`, `ClearResults`, verbose logging: upstream's raft doesn't use them.
- raftpb: `TestProtoMemorySizes` (`raft_test.go`): Go's in-memory struct sizes; Kova's struct layout is unspecified.
- quorum: `VoteResult`'s `VoteResult(n)` text for values outside the enum (an enum has none).

## Line counts

Non-blank lines without the licence header (Go from each file's `package` line, Kova after its `Ported to Kova` line). Go files under "Not ported" left out (`node.go` too, though `src/node.kova` keeps its types and counts), but `node_test.go`, ported in part, counted whole. `interaction_test.go` counts in raft's Go tests, its port in rafttest's. Total: the upstream packages.

| Package | Go | Kova | Go tests | Kova tests |
|---|---:|---:|---:|---:|
| quorum | 274 | 228 | 404 | 350 |
| raftpb | 1352 | 942 | 151 | 463 |
| tracker | 664 | 444 | 396 | 427 |
| confchange | 502 | 387 | 342 | 291 |
| raft | 4161 | 3432 | 8420 | 8554 |
| rafttest | 1304 | 1070 | 0 | 124 |
| total | 8257 | 6503 | 9713 | 10209 |
| datadriven (cockroachdb/datadriven, not upstream) | – | 588 | – | 147 |

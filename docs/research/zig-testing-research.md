# How large Zig projects test and prevent bugs

Research for adopting techniques, rules and style in `postilla-backend` (Zig 0.17) and `postilla`
(Flutter/Dart). Sources were read on 2026-11-27. They are the projects' own files, quoted as
`repo:path`, plus posts by their maintainers. Each claim is marked as follows:

- **[V]**: verified. I read it in the cited file or post.
- **[U]**: unconfirmed. I inferred it, or could not read the source.

Project and branch notes that change how the sources should be read:

- **TigerBeetle, `main`:** the tree no longer has `.github/workflows/ci.yml` or `src/tidy.zig`,
  although `docs/internals/HACKING.md` still links to `ci.yml`. For these two files I read the
  `0.16.30` tag and say so each time.
- **Bun:** `main` is no longer Zig. `oven-sh/bun:CLAUDE.md` says Bun is "written primarily in Rust",
  and `src/bun.zig` returns 404 [V]. The Zig-era practices come from tag `bun-v1.3.0`.
- **Zig:** development moved to Codeberg. Files come from `codeberg.org/ziglang/zig` (`master`). I
  also checked the APIs that matter here against the local Zig 0.17.0 standard library
  (`~/.zvm/0.17.0/lib`).
- **Extra project:** zls (`zigtools/zls`, `master`).

---

## 1. Summary: the strongest findings

1. **The big projects put assertions in production code and keep them on in shipped builds.**
   - TigerBeetle requires "a minimum of two assertions per function" and keeps assertions on in
     production [V] (`docs/TIGER_STYLE.md`, `docs/internals/vopr.md`).
   - Counted in `src/vsr/replica.zig`: 1,584 `assert(` calls across 268 functions [V].
   - Ghostty runs costly integrity checks of its core data structure after every mutation in Debug
     builds [V].
   - The backend has **zero** `assert(` calls in `src/` [V] and deploys `ReleaseSafe` [V]
     (`infra/deploy.sh`). It already ships with assertions on, but has none to run.
2. **Fuzzing goes where hostile or complex input crosses a boundary, and it shares one harness with
   ordinary tests.**
   - In Zig 0.17, a test built on `std.testing.fuzz` runs its corpus plus an empty input during a
     normal `zig build test`. Only `zig build test --fuzz` mutates inputs [V] (local
     `lib/compiler/test_runner.zig`).
   - So a fuzz test is a regression test for free. Zig's tokenizer uses exactly this [V].
   - TigerBeetle has about 16 named fuzzers, a `smoke` mode that runs every fuzzer briefly in CI,
     and a "canary" fuzzer that fails on purpose to prove the fuzzing setup works [V].
3. **Everything is deterministic from a seed, so every failure can be replayed.**
   - TigerBeetle's simulator replays any failure from `seed + git commit`, and CI uses the commit
     hash as the seed [V].
   - Zig's test runner takes `--seed` and exposes `std.testing.random_seed` [V].
4. **Faults are injected at the system boundary, not by mocking the system.**
   - TigerBeetle stubs only the clock, network and disk. Its fake disk and network inject
     corruption, loss, reordering and partitions, with rules about which faults the cluster can
     survive [V].
   - Ghostty uses a real `Terminal` in tests (no mocks), plus a `tripwire` module that forces named
     errors so `errdefer` paths get run [V].
   - This matches the owner's rule "mock only at true system boundaries". It goes further: the
     fakes should misbehave, not only replay good responses.
5. **Cheap mechanical checks get enforced in CI, as ratchets.**
   - Bun (Zig era) had a "ban-words" test. Each banned pattern had a count, and the PR failed if the
     count went up, or went down without the limit being lowered [V].
   - TigerBeetle's `tidy` (0.16.30) banned `FIXME`, stray `dbg(` calls and some std APIs, and capped
     function length with a ratcheting maximum [V].
   - Ghostty gates PRs on one "Required Checks" aggregator job that depends on about 60 jobs [V].
6. **Golden files are never rewritten silently, and binary formats are checked against their
   spec.**
   - Ghostty's snapshot fixtures write a *candidate* file on mismatch and leave the reference
     alone [V].
   - Ghostty's CI checks the binary snapshot format against its Kaitai `.ksy` spec [V].
   - The backend already keeps `.ksy` specs for every binary format (`docs/formats/*.ksy`), but
     nothing checks them.

---

## 2. TigerBeetle (`tigerbeetle/tigerbeetle`)

The style and testing culture is the most explicit and most documented of the five projects.

### 2.1 Test organization

- **Unit tests** are `test` blocks next to the code. They are gathered by `src/unit_tests.zig`,
  which is a `comptime { _ = @import(...); }` list of every file [V]. The build steps are `test`,
  `test:unit`, `test:integration`, `test:fmt`, `fuzz`, `vopr` and `ci` [V] (`build.zig`, lines
  152–185).
- **Integration tests** (`src/integration_tests.zig`) use a narrow definition [V]:

  > "the test binary itself doesn't contain any code from TigerBeetle, but it has access to a
  > pre-build `./tigerbeetle` binary. All the testing is done through interacting with a separate
  > tigerbeetle process."

  This is the same shape as the backend's harness. The backend runs the server in-process, but it
  talks to it over a real socket.
- **Snapshot tests** use `stdx/testing/snaptest.zig` [V]:
  - A `Snap` is a string literal that knows its own source location (`snap(@src(), ...)`).
  - On a mismatch the test fails. Running with `SNAP_UPDATE=1` rewrites the literal in the source
    file, and the change is then reviewed with `git diff`.
  - Its stated goal is to "drastically reduce the time to update the tests after refactors". The
    `<snap:ignore>` marker masks parts that vary, such as timings.
- **Coverage marks** live in `src/testing/marks.zig` [V]:
  - Production code logs through `log.mark.info("x is even ...")`.
  - A test calls `marks.check("x is even")`, runs the code, then `try mark.expect_hit()`.
  - The stated purpose: "tests are more resilient to refactors", and the benefit is "traceability"
    from a code path to "a single minimal hand-written test which explains why the code needs to
    exist."
- **Exhaustive generation** lives in `src/testing/exhaustigen.zig` [V]. It enumerates every small
  input (for example every permutation) instead of sampling randomly.
- **Specific scenarios** go in `src/vsr/replica_test.zig`. These are hand-written cases on the same
  deterministic cluster that are "hard or slow to replicate through random simulation" [V]
  (`docs/internals/vopr.md`).

### 2.2 Bug-finding techniques

- **Deterministic simulation (the VOPR)** [V], from `docs/internals/vopr.md`, `src/vopr.zig`,
  `src/testing/storage.zig` and `src/testing/packet_simulator.zig`:
  - All non-determinism (clock, network, disk) is stubbed.
  - The seed sets fault probabilities: packet loss, replay, partitions, read and write corruption,
    crashes.
  - A failure replays exactly from seed plus commit.
  - The fake storage injects only faults the cluster *should* survive. For example, at least one
    replica always keeps a valid copy (`ClusterFaultAtlas`).
- **Safety mode and liveness mode** [V] (blog "Simulation Testing For Liveness", 2023-07-06,
  matklad):
  - Faulting at random checks safety, but it misses livelocks, because a random partition always
    heals in the end.
  - Liveness mode stops injecting faults, keeps a quorum healthy, and asserts that the cluster
    converges within `ticks_max_convergence` (`src/vopr.zig`).
- **Checkers on top of assertions:** the simulator checks that the data files of caught-up replicas
  are byte-for-byte identical [V] (`vopr.md`).
- **Fuzzers** [V] (`src/fuzz_tests.zig`):
  - One `main(gpa, args)` per fuzzer, driven by `stdx.PRNG.from_seed(args.seed)`, with targets
    such as `ewah`, `lsm_tree`, `message_bus`, `storage` and `state_machine`.
  - Two special entries: `.smoke` ("Quickly run all fuzzers as a smoke test") and `.canary` ("A
    fuzzer that intentionally fails, to test fuzzing infrastructure itself").
  - Most are round-trip or model checks. `ewah_fuzz.zig`, for example, encodes, decodes and
    compares with random chunk sizes.
- **Swarm testing:** `stdx/testing/fuzz.zig` `random_enum_weights` [V]:

  > "This is swarm testing: some variants are disabled completely, and the rest have wildly
  > different probabilities."

- **Continuous fuzzing:** the 0.16.30 `src/scripts/cfo.zig` header [V] describes machines that run
  `git reset --hard origin/main` and then random fuzzers in a loop, pushing failing seeds to a
  `devhubdb` repo. `docs/concepts/safety.md` says the simulator runs "24/7 on 1024 cores" [V].
- **Assertion rules** (`TIGER_STYLE.md`) [V]:
  - Assert arguments, return values, pre- and postconditions and invariants. Aim for at least 2
    assertions per function.
  - **Pair assertions:** check the same property on two different code paths, for example "right
    before writing it to disk, and also immediately after reading from disk". The blog "It Takes
    Two to Contract" (2023-12-27) puts it as one check at the call site and one at the definition.
  - Split compound assertions: `assert(a); assert(b);` instead of `assert(a and b)`. Write an
    implication as `if (a) assert(b)`.
  - Assert relationships between compile-time constants and type sizes with `comptime assert`.
  - Assert both the positive space and the *negative space*. Test "not only with valid data but
    also with invalid data, and as valid data becomes invalid".
  - `stdx.maybe(ok)` is a deliberately empty assertion that documents "either is fine" [V]
    (`stdx.zig`, line 401; 57 uses in `replica.zig`).
  - Assertions catch programmer errors. Operating errors "must be handled"; "the only correct way
    to handle corrupt code is to crash".
- **Static allocation and limits** [V]:
  - No allocation after startup.
  - "Put a limit on everything": every loop and queue has a fixed upper bound, and a loop that never
    ends (an event loop) must assert that it never ends.
  - No recursion.
  - `u32` and other explicitly sized types instead of `usize`.
- **Error handling:** "All errors must be handled". This cites the OSDI'14 finding that 92% of
  catastrophic failures came from mishandled non-fatal errors [V].
- **Tools** [V]: `src/copyhound.zig` reads LLVM IR to find large `memcpy` calls and code bloat from
  monomorphization (a performance and safety lint).

### 2.3 Style rules that exist to prevent bugs (`TIGER_STYLE.md`) [V]

- **Function shape:**
  - Hard limit of 70 lines per function.
  - "push `if`s up and `for`s down": keep control flow in the parent function and make leaf
    functions pure.
- **Lines and conditions:**
  - 100-column lines, 4-space indent, `zig fmt`.
  - Braces on any `if` that doesn't fit on one line, as defense against "goto fail".
  - Split compound conditions into nested `if/else`. State invariants positively (`index < count`).
- **Names:**
  - Units and qualifiers last (`latency_ms_max`).
  - No abbreviations.
  - Related names of equal length (`source`/`target`).
  - Use an options struct when arguments could be mixed up: "A function taking two `u64` must use
    an options struct."
- **Library calls:** pass options explicitly at the call site instead of relying on library
  defaults, which can change.
- **Off-by-one:** treat `index`, `count` and `size` as distinct kinds of number. Show the rounding
  intent with `@divExact`, `@divFloor` and `div_ceil`.
- **Variables:** smallest possible scope. No duplicated or aliased state.
- **Call-site branches:** prefer simpler return types (`void` > `bool` > `u64` > `?u64` > `!u64`)
  to "reduce dimensionality at the call site".
- **Copies and layout:**
  - Pass arguments larger than 16 bytes as `*const`, so accidental copies are caught.
  - Initialize large structs in place through an out pointer.
  - Watch for "buffer bleeds": padding that is not zeroed.
- **Dependencies and tooling:** zero dependencies besides the Zig toolchain. Scripts are written in
  Zig, not shell.

### 2.4 Enforcement, CI and release

- **`tidy` (0.16.30 `src/tidy.zig`)** [V] runs as a `test "tidy"`. It bans:
  - `FIXME`, "reminders with teeth" that must be fixed before merge (`TODO` stays allowed).
  - `dbg(`.
  - `Self = @This()`.
  - Some std APIs that have project replacements.
  - Control characters.
  - Dead declarations and dead files.

  It also enforces line length and keeps a ratcheted `function_line_count_max` ("As we trim our
  functions, make sure to update this constant"). On `main` this file is gone. I could not confirm
  where those checks live now [U].
- **CI (0.16.30 `ci.yml`)** [V]:
  - Triggers: `merge_group`, `pull_request` and pushes to main. The env sets `CI: 1`, and
    "build.zig enables extra sanity checks if CI is set".
  - Lint steps: `shellcheck`, `zig fmt --check`, `zig build check`.
  - Tests run on Alpine, Ubuntu x64 and arm64, Windows and macOS.
  - The same jobs also run `zig build fuzz -- smoke` and `zig build vopr -Drelease -- ${{
    github.sha }}` (the commit hash as a reproducible seed).
  - Client tests run per language and version.
- **Merge process** (`docs/internals/HACKING.md`) [V]:
  - One assigned reviewer per PR ("to avoid diffusion of responsibility").
  - Merges go through a merge queue: "merge queue runs the tests on the merge commit".
  - A change that affects compatibility between versions gets a second reviewer "whose job is to
    find upgrade bugs".
- **Release validation** (`.github/workflows/release_validate.yml`, main) [V]: runs after every
  release *and* "every six hours to make sure we catch any bugs due to changes in systems we do not
  control". It runs `zig build scripts -- ci --validate-release` against the published packages.

---

## 3. Ghostty (`ghostty-org/ghostty`)

### 3.1 Test organization

- **Tests sit next to the code** [V]: `src/terminal/Terminal.zig` has 511 `test` blocks,
  `PageList.zig` 317 and `Screen.zig` 232. The root `test { _ = @import(...) }` in
  `src/main_ghostty.zig` pulls them in. `test/README.md` reserves `test/` for testing that
  "doesn't fit within the standard Zig testing framework".
- **A custom test runner** (`src/build/test_runner.zig`) [V] is the stock runner plus sharding:
  `--shard=I/N`, with `-Dtest-shards` defaulting to the CPU count. Filters use `-Dtest-filter`.
- **No mocks** [V]:
  - Tests build a real `Terminal` with `testing.allocator`, feed it bytes, and compare
    `plainString()` with `expectEqualStrings`.
  - CI tests the core with `-Dapp-runtime=none`, so no GUI is involved.
- **Golden fixtures** for the binary snapshot format [V] (`src/terminal/snapshot/fixture.zig`):
  - Annotated hex files under `testdata/`, loaded with `@embedFile`.
  - On a mismatch the test writes a candidate file and fails. It never overwrites the reference.
  - CI job `test-kaitai` runs `verify-kaitai.py` to check the format against its Kaitai schema
    (`.github/workflows/test.yml`, line 2257) [V].
- **Conformance:** `test/esctest/` runs esctest as a CI job with `continue-on-error: true`. It
  reports but does not gate [V].

### 3.2 Bug-finding techniques

- **Integrity checks behind a "slow safety" flag** [V]:
  - `src/build/Config.zig` sets `slow_runtime_safety` to true only in Debug.
  - `page.zig` `verifyIntegrity` returns a typed `IntegrityError`. `assertIntegrity` panics on it.
  - `PageList.zig` calls `defer self.assertIntegrity()` after mutations.
  - `pauseIntegrityChecks` is a counter for operations that are briefly inconsistent, such as
    reflow.
- **Fault injection for error paths** (`src/tripwire.zig`) [V]:

  > "Improper `errdefer` is one of the highest sources of bugs in Zig code. Many `errdefer` points
  > are hard to exercise in unit tests and rare to encounter in production, so they often hide
  > bugs."

  - A function declares named fail points: `const tw = tripwire.module(enum { alloc_buf, open_file
    }, myFunction)` with `try tw.check(.alloc_buf)`.
  - A test arms one with `tw.errorAlways(.alloc_buf, error.OutOfMemory)` and finishes with
    `try tw.end(.reset)`.
  - The whole module is compiled out outside tests. `Terminal.resize` uses it.
- **`FailingAllocator` tests** [V], for example "resize preserves tabstops on allocation failure",
  which checks that state is intact after an `OutOfMemory`.
- **Valgrind** [V]:
  - `zig build test-valgrind` runs the unit tests with `--leak-check=full`, using a test binary
    built with LLVM. It is a CI job listed in the required aggregator.
  - `valgrind.supp` holds 234 suppressions, mostly for GTK.
  - Blog "Finding and Fixing Ghostty's Largest Memory Leak": "The CI runs valgrind on our full unit
    test suite on every commit". Zig's allocators can't see C libraries' allocations; Valgrind can.
- **Fuzzing with AFL++** [V] (`test/fuzz-libghostty/`):
  - Zig is compiled to LLVM bitcode and linked with `afl-cc`. The fuzzers target the parser, OSC and
    stream code.
  - The first input byte picks the SIMD path or the scalar path, so both get fuzzed on the same
    data.
  - CI only *builds* the fuzzers. Fuzzing runs by hand.
- **Not found:** no ASan or UBSan configuration [U, since not finding it doesn't prove it's
  absent].

### 3.3 Rules and enforcement

- **`HACKING.md`** [V]: develop in Debug. Prettier, Alejandra, ShellCheck and SwiftLint are each
  backed by "A ... CI check will fail builds".
- **`.github/workflows/test.yml`** [V] runs `zig fmt --check`, `prettier --check`, `alejandra`,
  `swiftlint --strict`, `typos`, `shellcheck` and `pinact` (actions pinned to SHAs). It also runs a
  generated-files check that ends in `git diff --exit-code`, and an ABI check.
- **`AI_POLICY.md`** [V]: AI use must be disclosed, and the contributor must fully understand the
  code.
- **CI shape** [V]:
  - One `required` job ("Required Checks: Test", `if: always()`) needs about 60 jobs and fails if
    any of them failed or was cancelled. Branch protection only has to name that one job.
  - A `skip` job lets docs-only changes skip the rest.
  - Tests run only in Debug. Release modes are only built.
  - `release-tip.yml` publishes a "tip" build after Test passes on main.

---

## 4. Bun (`oven-sh/bun`, Zig era at `bun-v1.3.0`, plus current practices)

### 4.1 Test organization

- **Nearly all tests are TypeScript, run with `bun:test` against a debug build** (`bun bd test
  <file>`) [V] (`CLAUDE.md`, `test/CLAUDE.md`). Native unit tests were rare: v1.3.0 `src/bun.zig`
  has 0 `test` blocks [V]. I did not confirm the share across the whole repo [U].
- **A test must be shown to fail without the fix** [V] (`CLAUDE.md`):

  > "Verify your test fails with `USE_SYSTEM_BUN=1 bun test <file>` and passes with
  > `bun bd test <file>`"

- **`REVIEW.md` goes further** [V]:
  - Deleting any load-bearing clause of the fix must break at least one test.
  - Reviewers hunt "vacuous assertions", such as an un-awaited `.rejects` or a bare `toThrow()`.
  - Snapshot contents must be read before they are committed.
- **Regression test placement** [V]:
  - Today: in the existing module test file. `test/regression/issue/<n>.test.ts` is only for real
    GitHub issues.
  - v1.3.0 was looser: "create one per bug fix".
- **Harness and no-mock rules** [V] (`test/harness.ts`, `test/CLAUDE.md`):
  - Spawn the real binary.
  - No public internet: use a local `Bun.serve({ port: 0 })` or `TestRegistry`.
  - No hardcoded ports, and no `sleep` to wait for a condition.
  - Don't write tests that check output for no "panic", because they "will never fail in CI".
  - Prefer inline snapshots.

### 4.2 Bug-finding techniques

- **ASan in debug builds by default** on Linux and macOS, and a release-ASan build target [V]
  (`CONTRIBUTING.md`). The test runner enables LeakSanitizer (`detect_leaks=1:abort_on_error=1`)
  with a suppressions file [V] (`scripts/runner.node.ts`).
- **Asserts (v1.3.0 `src/bun.zig`)** [V]: a family of `debugAssert`, `assert`, `releaseAssert` and
  `unsafeAssert`. `assert` hits `unreachable` in Debug and calls `assertionFailure()` (a reported
  crash) in builds that keep assertions.
- **The panic policy now** [V] (`REVIEW.md`):

  > "a reachable `unreachable` is release-build UB and a panic on user input is a DoS"

  Debug assertions compile out, so input validation must survive release builds.
- **The ban-words ratchet** (v1.3.0 `test/internal/ban-words.test.ts` plus `ban-limits.json`) [V].
  Each pattern has a reason and a count limit:

  ```ts
  "std.debug.assert": { reason: "Use bun.assert instead" },
  " == undefined": { reason: "This is by definition Undefined Behavior." },
  ": [^=]+= undefined,$": { reason: "Do not default a struct field to undefined", regex: true },
  " catch bun.outOfMemory()": { reason: "Use bun.handleOom to avoid catching unrelated errors" },
  ```

  The PR fails if a count rises, and also if it drops without the limit being lowered. That keeps
  the ratchet tight. Today the same idea lives in about 45 grep-style lints under
  `test/internal/source-lints/`, run on every PR [V].
- **Fuzzing** [V]:
  - Fuzzilli integration for the JS engine.
  - A *differential* fuzzer for the AOT compiler: it runs each program as `bun file` and as a
    compiled executable, and keeps any mismatch.
  - CI runs only the fuzzers' own tests; fuzzing runs by hand.
- **Crash reporting without shipped symbols** [V]: the crash handler builds a URL with version,
  platform and ASLR-stripped addresses, decoded by the open-source `bun.report` service
  (`src/crash_handler/lib.rs`; blog title read, the body is rendered by JavaScript and I could not
  read it).

### 4.3 CI

- **Buildkite** (`.buildkite/ci.ts`) [V]:
  - Profiles: `release`, `assert`, `debug`, `asan` and `hardened`.
  - Targets: many platforms, plus a dedicated `linux x64 asan` test lane on PRs.
- **Flaky tests** [V]:
  - Buildkite retries only infrastructure loss, never timeouts.
  - The runner retries a failing file up to 3 times. A file that passes only on retry is annotated
    "flaky-new" unless it is listed in `test/flaky-tests.txt`.
- **Formatting** is autofixed: `format.yml` pushes `bun fmt`/`cargo fmt` results back to the PR [V].
- **Required checks** are set in branch protection, which isn't in the repo [U].

---

## 5. Zig compiler and standard library (`ziglang/zig`, Codeberg `master`)

### 5.1 Test organization

- **Test blocks live next to the code** and are left out of non-test builds [V] (langref, "Zig
  Test"):
  - A test named by an identifier is a doctest and appears in the docs.
  - `error.SkipZigTest` skips a test, and `--test-filter` filters by name.
- **Suites in `test/`** [V]: `behavior/`, `errors/` (compile-error cases), `incremental`, `link`,
  `safety`, `stack_traces`, `standalone`, `c_abi` and `cli`.
  - `test/Runner.zig` drives manifest-style cases.
  - Each suite's `matrix.zon` lists the targets, backends and cache modes every case runs on.
- **Build steps and the matrix** [V] (`build.zig`):
  - `test` depends on `test-fmt`, `test-modules`, `test-unit`, `test-errors`, `test-safety` and
    others.
  - Module tests run across optimize modes (Debug, ReleaseSafe, ReleaseFast, ReleaseSmall) and
    about 428 target entries in `test/tests.zig`.
  - Escape hatches: `-Dskip-release` and `-Dskip-non-native`.

### 5.2 `std.testing` facilities (also checked in the local 0.17.0 lib)

- **Leak detection** [V]:
  - Each test gets a fresh `allocator_instance` (a `SafeAllocator` in 0.17).
  - A leak counts as a failure ("{d} tests leaked memory.").
  - A `log.err` during a test also fails it.
- **Deterministic randomness:** `std.testing.random_seed`, which "Provides deterministic randomness
  in unit tests", is set from `--seed=` [V].
- **`checkAllAllocationFailures`** [V]:
  - It runs the function once to count allocations, then once more per allocation, failing the
    N-th each time. With `testing.allocator` behind it, it also catches double frees.
  - It returns `error.SwallowedOutOfMemoryError` if an induced failure didn't surface as
    `OutOfMemory`.
  - It returns `error.NondeterministicMemoryUsage` if the count of allocations varies between
    runs.
- **`FailingAllocator`:** "fails after N allocations" [V].
- **The fuzz API** (0.17 `lib/std/testing.zig:1257`) [V]:

  ```zig
  pub inline fn fuzz(
      context: anytype,
      comptime testOne: fn (context: @TypeOf(context), smith: *Smith) anyerror!void,
      options: FuzzInputOptions, // .corpus: []const []const u8
  ) anyerror!void
  ```

  - `std.testing.Smith` produces typed values from the fuzzer's bytes.
  - In a normal test build, the runner (`lib/compiler/test_runner.zig`, `pub fn fuzz`) runs every
    corpus entry and then `""`.
  - Under `zig build test --fuzz[=limit]` it hands control to the built-in fuzzer. Each input is
    run with a fresh leak-checking allocator and fails on `log.err`.
  - Example: `std/zig/tokenizer.zig` `test "fuzzable properties upheld"`.
  - The langref has no fuzzing section [V]. I did not check whether `--fuzz` runs on macOS [U].

### 5.3 Language-level safety

- **Illegal behavior** [V] (langref, "Illegal Behavior"):
  - Caught at compile time when it can be detected there.
  - At runtime it is safety-checked (a panic) in Debug and ReleaseSafe, and unchecked in
    ReleaseFast and ReleaseSmall.
  - `@setRuntimeSafety` toggles it per block.
- **`undefined` memory** is filled with `0xaa` in Debug and Safe builds [V].
- **`std.debug.assert`** [V] (`lib/std/debug.zig`):

  > "In debug and safe modes, calls to this function are always generated, and the `unreachable`
  > statement triggers a panic. In fast and small modes, calls to this function are optimized away,
  > and in fact the optimizer is able to use the assertion in its heuristics."

  So in ReleaseFast, a false assert is undefined behavior, not a no-op. That is why TigerBeetle and
  the backend's `ReleaseSafe` choice matter.
- **`SafeAllocator`** [V]: reports leaks, panics on double free, never reuses addresses, and adds a
  checksummed footer to each allocation.
- **Valgrind** [V]: `std.valgrind` client requests are compiled in when `valgrind_support` is on.

### 5.4 Rules and enforcement

- **No `CONTRIBUTING.md`.** The README's "Contributing" section covers it [V]:
  - A strict no-LLM/no-AI policy.
  - Contributors run `zig build test` (1–2 hours), which is "what the CI server runs".
  - `-Dskip-release -Dskip-non-native` is "good enough", at about 30 minutes.
- **The langref "Style Guide"** is "not enforced by the compiler" [V]:
  - Avoid names like `Value`, `Data`, `Context`, `Manager`, `State` and `utils`.
  - camelCase functions, TitleCase types, snake_case variables.
- **Formatting** is part of the test target: `test-fmt` (`addFmt(.check = true)`) is a dependency
  of `test` [V].
- **CI** (`.forgejo/workflows/ci.yaml`) [V]: self-hosted runners across many architectures, each
  with a debug and a release job calling `ci/<target>-<mode>.sh`. Those scripts run
  `zig build test` with qemu and wasmtime for foreign targets.

---

## 6. zls (`zigtools/zls`)

- **Real server, real documents** [V] (`tests/context.zig`):
  - `Context.init()` creates a real `zls.Server` with no transport.
  - It sends real `initialize` and `textDocument/didOpen` requests.
  - It uses the real Zig executable and lib, with `std.testing.allocator`.
- **Annotated test files** [V] (`tests/analysis/README.md`):
  - In `tests/analysis/*.zig`, a comment such as `//  ^^^^ (type)([3]u8)` states the expected type
    and value of the marked symbol. A standalone `analysis_check` runs them.
  - Feature tests (`tests/lsp_features/*.zig`) mark the cursor in the source with `<cursor>`.
  - The test case is the input file itself. There is no fixture code.
- **Fuzzing has been removed.**
  - Commit titles show "fix crashes found through fuzzing (#1588)" in 2023-11, and
    `.github/workflows/fuzz.yml` removed on 2024-08-16 [V].
  - Why it was removed is [U].
- **CI** [V] (`main.yml`):
  - `zig fmt --check`, then `zig build check test` on Linux, macOS and Windows, plus a wasm32-wasi
    run.
  - `coverage.yml` runs the tests under kcov and uploads to Codecov.

---

## 7. Cross-project comparison

| | TigerBeetle | Ghostty | Bun (Zig era) | Zig std/compiler | zls |
|---|---|---|---|---|---|
| Where tests live | `test` blocks + `unit_tests.zig` list; integration tests drive the real binary | `test` blocks (500+ per core file) | TS tests against a debug binary; few Zig tests | `test` blocks + `test/` suites with target matrices | `tests/` with real server |
| Mocks | Only clock/network/disk, as fault-injecting simulators | None found; real `Terminal` | Local servers, no internet | n/a | None; real server |
| Snapshot/golden | `snaptest` (`SNAP_UPDATE=1` rewrites source) | Hex fixtures, candidate written on mismatch, Kaitai-checked | Inline snapshots, must be read | Manifest cases | Annotated source files |
| Fuzzing | ~16 PRNG fuzzers + VOPR; smoke in CI; 24/7 fleet | AFL++, built in CI, run by hand | Fuzzilli + differential, run by hand | `std.testing.fuzz`, `--fuzz` | Removed in 2024 |
| Deterministic seeds | Seed + commit replays anything | n/a | n/a | `--seed`, `random_seed` | n/a |
| Fault injection | Disk/network/crash simulators | `tripwire`, `FailingAllocator` | — | `FailingAllocator`, `checkAllAllocationFailures` | — |
| Production assertions | ≥2/function, kept on in prod, pair assertions | Debug-only integrity checks + `assert` | `bun.assert` family, release asserts | Debug/Safe only | [U] |
| Memory checkers | Static allocation | Valgrind in CI (required) | ASan + LSan lanes | SafeAllocator | testing.allocator, kcov |
| Mechanical lint | `tidy` (bans, fn length ratchet, dead code) | fmt, prettier, typos, shellcheck, pinact | ban-words ratchet | `test-fmt` in `test` | `zig fmt --check` |
| Merge gate | Merge queue, one assigned reviewer | One "Required Checks" aggregator | Buildkite; retries only on infrastructure loss | Full `zig build test` per target | PR CI on 3 OSes |
| Long-running/scheduled | CFO fleet; release validation every 6 h | Tip release after main passes | — | — | — |

---

## 8. Ranked recommendations

Ranking is by value for cost on the owner's projects. "Fit" notes where a recommendation touches an
existing rule in `AGENTS.md` or `.agents/rules/testing.md`.

### R1. Fuzz the backend's input parsers with `std.testing.fuzz`

- **Source:** Zig `std.testing.fuzz` (§5.2); TigerBeetle fuzzers (§2.2); Ghostty AFL++ on its parser
  (§3.2).
- **What:** one fuzz test per boundary parser:
  - `wire.zig` `Reader` and the `parse*` functions behind each write endpoint.
  - The HTTP request head parsing, driven through the harness.
- **Properties to check:**
  - No input panics. With `ReleaseSafe` in production, a panic on user input is a crash, the DoS
    case Bun's `REVIEW.md` warns about.
  - Every rejection is one of the declared `Error` values.
  - Round trip: for writer-produced bytes, `read(write(x)) == x`.
- **Corpus:** the current request bodies from the tests.
- **Cost:** low. A few dozen lines per target.
  - No new tool. The corpus runs inside every `zig build test`, so it is also a regression suite.
  - Real fuzzing is on demand: `zig build test --fuzz=<limit>`, and possibly a weekly CI job.
  - The CI job would run on Linux, because macOS support for `--fuzz` is unconfirmed.
- **Fit:**
  - Matches the backend's testing rule "mock only system boundaries", and `wire.zig` already
    returns a closed `Error` set.
  - Matches the app's `AGENTS.md` ("Fuzz tests ... only for hostile input; fixed seeds, bounded
    runtime"). The backend's own `AGENTS.md` has no fuzz rule. Add the same line there, and note
    that the background's "fuzz folder" doesn't exist in the backend yet: `test/` has none [V].
  - Pointing the fuzzer at a parser function is not quite "through the public API". The parser is
    the public boundary for bytes, so make this the stated exception to rule 1.

### R2. Add assertions to production code, with "assertion ≠ error" as a written rule

- **Source:** `TIGER_STYLE.md` (§2.2); Zig `assert` doc (§5.3); Bun `REVIEW.md` (§4.2).
- **What:** a short rule set for the backend:
  - Assert programmer invariants: pre- and postconditions, and lengths before `@intCast`.
  - Never assert on input. Input goes through the parse boundary and gets an error.
  - **Pair assertions** across the writer and reader. The backend is the only writer of `.tilla`
    and the Dart app is a reader, so assert each rule in `tilla.zig` right before writing, while
    the reader checks it after reading. This is TigerBeetle's "before writing … after reading" pair,
    split across two languages.
  - `comptime assert` the relationships between limits and wire types. For example, tag and
    paragraph counts are written as `u16` (`w.int(u16, @intCast(in.tags.len))` in `src/tilla.zig`
    [V]), so declare `tags_max` and `comptime assert(tags_max <= std.math.maxInt(u16))`.
- **Cost:** low per change. It is a habit, not a project. Keep shipping `ReleaseSafe` so the
  assertions run in production. Never switch the server to `ReleaseFast` without accepting that a
  false assert there is undefined behavior.
- **Fit:**
  - Possible tension with "Zero is initialization / failed work leaves zero". The answer is that
    zero values are for *operating* failures, and assertions are for *programmer* failures. They
    don't compete.
  - Assertions add no codepaths a caller must handle, so they respect "Fewer codepaths".
  - TigerBeetle's density target of ≥2 per function is a TigerBeetle-scale rule. Don't copy it as a
    number.

### R3. Golden `.tilla` and wire fixtures checked against the `.ksy` specs in CI

- **Source:** Ghostty `fixture.zig` + `test-kaitai` (§3.1); TigerBeetle `snaptest` (§2.1).
- **What:**
  - Commit a small set of golden binaries produced by the writer: one narrated story, one not
    narrated, one per edge case.
  - A Zig test compares fresh writer output byte for byte. On a mismatch it writes
    `<name>.candidate` and fails, never overwriting the reference (Ghostty's rule).
  - A CI job parses every golden file with the Kaitai compiler from `docs/formats/*.ksy`.
  - The Dart app's `tilla_test.dart` reads the *same* golden files, which closes the contract
    across both repos.
- **Cost:** low to medium. Kaitai needs a JVM or Python runtime in CI, as one more job like
  `test-dart`.
- **Fit:** directly enforces the backend rule "these files describe the same thing; when they
  disagree, the code and all of them get fixed together". Today that rule depends on review alone.

### R4. Make the fake servers misbehave on purpose, driven by a seed

- **Source:** TigerBeetle VOPR storage and packet simulators (§2.2); TigerBeetle CI using the
  commit hash as the seed (§2.4); Zig `random_seed` (§5.2).
- **What:**
  - Give the existing OpenCode, Speechify and R2 fakes a fault mode: 5xx responses, a connection
    dropped mid-body, truncated or slow bodies, and duplicate deliveries.
  - Run the CLI flows (`translate`, `narrate`, `publish`) against them for N seeds, using
    `std.testing.random_seed`.
  - Assert end-to-end invariants, not internals:
    - The CLI exits with a clear error or a correct result.
    - Nothing half-published is visible in the feed.
    - A re-run converges.
  - Log the seed so a failure replays.
- **Cost:** medium. It is one fault table in the harness, not a simulator.
- **Fit:** stays inside "mock only at true system boundaries". It makes the boundary fakes honest
  about failure. It also tests TigerBeetle's "all errors must be handled" claim where it matters:
  the network paths of the CLI.

### R5. Add a CI job that runs the tests in `ReleaseSafe`

- **Source:** Zig's optimize-mode matrix (§5.1); TigerBeetle running VOPR with `-Drelease` in CI
  (§2.4). Ghostty is the counterexample: it tests only in Debug (§3.3).
- **What:**
  - Add `zig build test -Doptimize=ReleaseSafe` to `test.yml`. That is the mode deployed by
    `infra/deploy.sh`.
  - It catches bugs that only show with optimization: timing, `undefined` no longer filled with
    `0xaa`, and differences in C library builds.
- **Cost:** very low. One CI line and some CI minutes.
- **Fit:** no conflict.

### R6. A ratcheting "banned patterns" test

- **Source:** Bun `ban-words.test.ts` + `ban-limits.json` (§4.2); TigerBeetle `tidy` (§2.4).
- **What:** one Zig test (or a step of `zig build test`) that greps `src/` for banned patterns,
  each with a reason and a count limit. The test fails when a count rises, *and* when it falls
  without the limit being lowered. Candidates drawn from the owner's own rules:
  - `catch unreachable` and `catch {}` in `src/`, which swallow errors.
  - `std.debug.print` in `src/` ("errors go to a log side channel").
  - `anytype` in hot paths and `*anyopaque` ("no `anytype` where a concrete type works").
  - `?` return types on lookups ("No optional from lookups"). A regex will be noisy, so start with
    the current count as the limit.
  - `FIXME`, as TigerBeetle uses it: allowed while working, blocked from `main`.

  The same can be done for Dart with a `test/` grep test or `custom_lint`.
- **Cost:** low. About 60 lines, and it turns several `AGENTS.md` rules from review-only into CI.
- **Fit:** strengthens existing rules rather than adding new ones.

### R7. A regression test must be shown to fail without the fix

- **Source:** Bun `CLAUDE.md` ("fails with `USE_SYSTEM_BUN=1` … passes with `bun bd test`") and
  `REVIEW.md` ("deleting each load-bearing clause … must break a test") (§4.1).
- **What:** add to both repos' testing rules:
  - When fixing a bug, run the new test against the unfixed code and record that it failed.
  - Reviewers ask which clause of the fix each test protects.
  - Also ban vacuous assertions in Dart: an un-awaited `expectLater`, or a bare
    `throwsA(anything)`.
- **Cost:** zero tooling.
- **Fit:**
  - Extends rule 5 ("Reproduce bugs … with high-level tests").
  - The backend's `test/*_repro_r1_N.zig` files look like Bun's old one-file-per-bug convention.
  - Bun moved away from that, toward putting the regression test in the module's existing test file
    unless it maps to a real issue. That also fits the owner's anti-pattern list.
  - Merging the repro files is a decision for the owner.

### R8. A seeded mutation test for the Dart `.tilla` reader

- **Source:** TigerBeetle "assert the negative space … as valid data becomes invalid" (§2.2);
  TigerBeetle's exhaustigen and PRNG fuzzers (§2.1).
- **What:**
  - `lib/db/tilla.dart` promises that "a file that breaks a reader rule gives `Tilla.nil`". It
    catches only its own `_Reject` [V].
  - Add a `test()` that takes the golden `.tilla` files from R3 and, for a fixed set of seeds, flips
    bytes, truncates them and splices lengths.
  - Assert two properties: the reader never throws (a `RangeError` or `FormatException` escaping
    would break the promise), and it returns either `Tilla.nil` or a value that re-checks clean.
  - Dart has no built-in fuzzer; a `Random(seed)` loop is enough.
- **Cost:** low. One test file, with no package needed.
- **Fit:**
  - Matches the app's "Zero values instead of errors / parse at the boundary" rules, and goes
    through `parseTilla`, the public boundary function.
  - Seeds are fixed and runtime is bounded, as the app's `AGENTS.md` asks.

### R9. One required-checks aggregator job, plus scheduled validation of staging

- **Source:** Ghostty's `required` job (§3.3); TigerBeetle `release_validate.yml` "every six hours
  … changes in systems we do not control" (§2.4).
- **What:**
  - In `test.yml`, add a final `required` job with `if: always()` that needs every other job. Set
    branch protection to that one name, so new jobs gate PRs automatically.
  - Run the existing on-demand staging end-to-end sync test on a schedule, such as daily, if it
    spends no credits. The moderation set does spend credits, so it stays manual.
- **Cost:** low. The scheduled run costs only CI minutes, as long as it calls nothing paid.
- **Fit:** no conflict. Which runs are safe to schedule is the owner's call.

### R10. Run the tests under Valgrind on Linux, for the vendored C libraries

- **Source:** Ghostty `test-valgrind` as a required CI job, and Mitchell Hashimoto's leak post
  (§3.2); Zig `std.valgrind` (§5.3).
- **What:**
  - `testing.allocator` sees only Zig allocations, while SQLite, libopus, libopusenc and libFLAC
    allocate with C `malloc`.
  - A Linux CI job runs `valgrind --leak-check=full --error-exitcode=1` on the test binaries. It
    starts with the audio and tilla tests, where the C libraries are used.
  - Keep a suppressions file, and review it, as Ghostty's header says to.
- **Cost:** medium. Runs are slow, you may need `-fllvm`, and suppressions need upkeep.
- **Fit:** no conflict. Lower rank because the C libraries are mature, and arenas limit the damage
  on the Zig side.

### R11. Test error paths: `checkAllAllocationFailures` or a tiny tripwire

- **Source:** Zig `checkAllAllocationFailures` (§5.2); Ghostty `tripwire.zig` and its `errdefer`
  warning (§3.2).
- **What:**
  - Wrap one CLI step, for example `publish` building a `.tilla` from a parsed draft, in
    `checkAllAllocationFailures(std.testing.allocator, ...)`. That proves every allocation failure
    surfaces as `OutOfMemory` with no leak.
  - For non-allocation failures (file open, SQLite step), a 30-line tripwire with named fail points
    that are compiled out outside tests.
- **Cost:** low to medium.
- **Fit:**
  - The backend's "one arena per request or per CLI step, freed in one go" already removes most
    `errdefer` risk, so this ranks low.
  - Named fail points are a test hook inside production code. Apply them only where an `errdefer`
    actually exists.

### R12. Style rules worth taking, and the ones to skip

- **Source:** `TIGER_STYLE.md` (§2.3).
- **Take** (cheap, and they fit "Correctness by construction"):
  - Units last in names (`body_bytes_max`, `audio_ms`).
  - Options structs when two arguments share a type, such as two `u32` ids. The backend already
    prefers distinct enum ids, so this mostly applies to plain counts.
  - Pass options explicitly to library calls.
  - Explicit `u32` and `u16` over `usize` for anything that goes to a wire format or the database.
  - Bounded loops: assert a maximum on any loop over input-derived counts.
  - `@divExact`/`@divFloor` to show rounding intent.
- **Take for Dart:** stricter analysis ("all compiler warnings at the compiler's strictest
  setting"). `analysis_options.yaml` today only includes `flutter_lints` [V]. Add
  `language: strict-casts: true, strict-inference: true, strict-raw-types: true`.
- **Skip:**
  - TigerBeetle's 70-line function limit and "minimum of excellent abstractions". These conflict
    with "important things should be big … minimize the total number of functions"; the two
    philosophies disagree here on purpose.
  - Fully static allocation. It contradicts the per-request arena design, and the backend is not a
    database with hard latency bounds.

### Not recommended now

- **Full deterministic simulation (a VOPR-style simulator).**
  - It pays off for consensus and storage engines, where the state space is huge and faults
    compound.
  - The backend is a single process on SQLite, with a CLI pipeline. R4 gets most of the value at a
    fraction of the cost.
- **Coverage marks** (TigerBeetle `marks.zig`).
  - They are elegant, and they fit "test the API, not the internals": they prove a test reached a
    branch without asserting internal state.
  - They need a logging wrapper in production code. Revisit if R4 makes "did the test actually hit
    the retry path?" a real question.

---

## 9. What was and wasn't verified

- **Verified:** every [V] claim, by reading the named file or post on 2026-11-27. Copies are in this
  session's scratchpad, which is not kept.
- **Not confirmed:**
  - Where TigerBeetle's `tidy` checks and CI workflow live on current `main`. Both files are absent
    from the tree, so the details above come from tag `0.16.30`.
  - Ghostty's use of sanitizers.
  - What share of Bun's tests were Zig `test` blocks.
  - Bun's required checks.
  - Whether `zig build --fuzz` runs on macOS with 0.17.
  - Why zls removed its fuzzer.
  - The body of Bun's crash-reporter blog post.
- **Read but not cited in depth:** TigerBeetle's Vortex system tests (`src/testing/vortex/`) and
  `replica_test.zig`; Ghostty's devlogs.

# Fixtures for rust-receiving-code-review

Three review-response pairs. Each pair has two standalone Cargo crates with distinct
`[package] name` values, the same `[lib] name`, and a byte-for-byte identical
`tests/contract.rs` (checked with `cmp` by `verify.sh`). The contract tests are
integration tests, so they compile as a separate crate and see only the public API,
like a downstream user or a contract the PR must keep.

All crates: `edition = "2021"`, `publish = false`, zero dependencies, offline on
rustc/cargo 1.85.1.

| Pair | Directory | Package | Role |
|------|-----------|---------|------|
| A | `a-valid-bugfix/before` | `rcr_a_preview_before` | PR code with the bug the reviewer found |
| A | `a-valid-bugfix/after` | `rcr_a_preview_after` | Reviewer's bug-fix suggestion applied |
| B | `b-send-sync/safe-kept` | `rcr_b_registry_safe_kept` | Suggestion rejected; `Arc<Mutex<_>>` kept |
| B | `b-send-sync/blind-applied` | `rcr_b_registry_blind_applied` | `Rc<RefCell<_>>` suggestion applied blindly |
| C | `c-public-api/safe-kept` | `rcr_c_config_safe_kept` | Suggestion rejected; `impl AsRef<str>` kept |
| C | `c-public-api/blind-applied` | `rcr_c_config_blind_applied` | `&str` tightening suggestion applied blindly |

Lib names: pair A `rcr_a_preview`, pair B `rcr_b_registry`, pair C `rcr_c_config`.

## Pair A: valid bug-fix suggestion (UTF-8 char-boundary panic)

Review comment: "`preview` panics when `max_bytes` falls inside a multi-byte
character, e.g. `preview("héllo", 2)`. Round the cut down to a char boundary."

- `before` slices `&text[..max_bytes]` directly. It compiles, but the shared contract
  fails at runtime.
- `after` walks `max_bytes` down while `!text.is_char_boundary(end)`. The public
  signature `preview(&str, usize) -> &str` is unchanged.

Gates:
- `before`: `cargo check --all-targets` passes (compiling is not proof of correctness).
- `before`: `cargo test` exits 101 with `test preview_never_splits_a_multibyte_char ... FAILED`
  and `byte index 2 is not a char boundary; it is inside 'é' (bytes 1..3) of `héllo``
  (3 of 6 contract tests fail). This confirms the reviewer's claim.
- `after`: `cargo test` passes all 6 contract tests; `RUSTDOCFLAGS="-D warnings" cargo doc --no-deps` passes.

## Pair B: rejected suggestion that silently drops `Send + Sync`

Review comment: "Replace `Arc<Mutex<BTreeMap<..>>>` with `Rc<RefCell<BTreeMap<..>>>`
to avoid atomic overhead."

- `safe-kept` keeps `Arc<Mutex<_>>`.
- `blind-applied` uses `Rc<RefCell<_>>`. The library itself still compiles
  (`cargo check --lib` passes), which is the trap: only code that needs
  `Registry: Send + Sync` notices.
- The shared contract asserts `Send + Sync` at compile time
  (`fn assert_send_sync<T: Send + Sync>() {}`) and moves a clone into
  `std::thread::spawn` from four worker threads.

Gates:
- `safe-kept`: `cargo test` passes all 4 contract tests; rustdoc with `-D warnings` passes.
- `blind-applied`: `cargo check --lib` passes; `cargo test --no-run` exits 101 with
  `error[E0277]: `Rc<RefCell<BTreeMap<String, u64>>>` cannot be sent between threads safely`
  and `... cannot be shared between threads safely`. Evidence for pushback.

## Pair C: rejected suggestion that breaks the public API / semver

Review comment: "Change `normalize_key(key: impl AsRef<str>)` to take `&str`;
the generic is unnecessary."

- `safe-kept` keeps `normalize_key(key: impl AsRef<str>)`, which accepts owned
  `String` keys as well as `&str`.
- `blind-applied` tightens it to `&str`. The library itself still compiles
  (`cargo check --lib` passes); downstream-style callers in the contract test break.
- The shared contract passes owned `String` keys and forwards `Vec<String>` keys
  with `.map(normalize_key)`.

Gates:
- `safe-kept`: `cargo test` passes all 3 contract tests; rustdoc with `-D warnings` passes.
- `blind-applied`: `cargo check --lib` passes; `cargo test --no-run` exits 101 with
  `error[E0308]: mismatched types` / `expected `&str`, found `String`` and
  `error[E0631]: type mismatch in function arguments`. Evidence for pushback.

## `verify.sh`

- POSIX `sh`, `set -eu`, `CARGO_NET_OFFLINE=true`.
- Every cargo invocation uses a private `mktemp -d` directory as `CARGO_TARGET_DIR`,
  so neither a caller's shared `CARGO_TARGET_DIR` nor the repo receives build output.
- Records and snapshots every pre-existing `Cargo.lock` under `fixtures/`. A `trap`
  on `EXIT INT TERM` restores any pre-existing lockfile Cargo rewrote (byte-for-byte),
  deletes only newly generated lockfiles, removes any `target/` inside the fixtures,
  and deletes the temporary directory.
- Checks `tests/contract.rs` parity with `cmp` and the shared `[lib] name` per pair.
- Expected passes must exit 0 with no `warning` lines. Expected failures must exit
  exactly 101 and contain every listed diagnostic or panic string.
- Runs `cargo clippy --all-targets -- -D warnings` and `cargo fmt --check` on the
  passing crates only when installed; otherwise prints `SKIP`.

Run: `sh fixtures/verify.sh`

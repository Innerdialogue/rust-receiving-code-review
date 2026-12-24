# rust-receiving-code-review

[![CI](https://github.com/Innerdialogue/rust-receiving-code-review/actions/workflows/ci.yml/badge.svg)](https://github.com/Innerdialogue/rust-receiving-code-review/actions/workflows/ci.yml)

A portable AI agent skill (`SKILL.md`) for evaluating and acting on **code-review feedback for Rust pull requests with technical rigour**. It treats review comments as claims to verify rather than instructions to execute: it reads and classifies every comment before editing, verifies each claim with `rustc`, `cargo check --all-targets`, `cargo test`, rustdoc, and Clippy, and checks Rust-specific regression traps (`Send`/`Sync` auto-trait loss, semver and public API breaks, `Drop` order and panic or error-type changes, `.clone()` removal versus lifetime churn, `unsafe` invariant erosion, and feature or MSRV impact). It then applies valid fixes one at a time with fresh Cargo gates, adapts suggestions whose concern is real but whose fix breaks a contract, and pushes back with evidence when a suggestion is wrong.

## When to use this skill

Use this skill when an agent has to respond to review feedback on Rust code, for example:

- **Incoming review comments:** inline comments, a review summary, or a reviewer's patch suggestion on a Rust PR, where each comment needs its own decision.
- **"Simpler" or "cleaner" suggestions:** changes such as `Arc` → `Rc`, `impl AsRef<str>` → `&str`, removing a `.clone()`, adding `unwrap`, or dropping `#[non_exhaustive]`, which can compile and still break downstream users.
- **Reported bugs or panics:** a reviewer reports a bug, panic, or edge case that should be confirmed with a failing test before and after the fix.
- **Contract conflicts:** feedback that conflicts with an existing contract, public API guarantee, MSRV, or feature matrix.

It is not for writing a review of someone else's diff (use a review skill instead), behaviour-preserving restructuring you initiated yourself (`rust-safe-refactor`), or investigating a bug with no review feedback involved (`rust-systematic-debugging`).

## What's inside

| Path | Purpose |
| --- | --- |
| [`SKILL.md`](SKILL.md) | Core agent workflow: classify every comment, verify claims with the toolchain, check regression traps, decide to apply, adapt, push back, or defer, apply valid fixes stepwise with fresh gates, plus stop/escalation triggers and reporting |
| [`references/classifying-review-comments.md`](references/classifying-review-comments.md) | Classification table mapping comment classes to the evidence and Rust gates that matter, and how to record a baseline |
| [`references/rust-regression-traps.md`](references/rust-regression-traps.md) | The seven Rust-specific regression traps in review suggestions and how to check each one |
| [`references/pushback-and-stepwise-application.md`](references/pushback-and-stepwise-application.md) | Decision matrix, evidence-based pushback structure, and stepwise application of valid fixes |
| [`fixtures/verify.sh`](fixtures/verify.sh) | Verification runner for the three review-response fixture pairs, including parity, expected-fail checks, Clippy, and rustfmt checks |
| [`fixtures/README.md`](fixtures/README.md) | Individual fixture crates, the review comment each pair models, and the gate results |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | Read-only CI (`contents: read`) validating `SKILL.md` frontmatter and running `fixtures/verify.sh` |

## Quick install

Clone or copy this repository as `rust-receiving-code-review` into your coding agent's skills directory (keeping `SKILL.md`, `references/`, and `fixtures/` together):

```sh
# Generic / shared agents directory
git clone https://github.com/Innerdialogue/rust-receiving-code-review.git .agents/skills/rust-receiving-code-review

# Claude Code
git clone https://github.com/Innerdialogue/rust-receiving-code-review.git .claude/skills/rust-receiving-code-review

# Cursor
git clone https://github.com/Innerdialogue/rust-receiving-code-review.git .cursor/skills/rust-receiving-code-review
```

Or point your agent directly at [`SKILL.md`](SKILL.md) before it responds to review feedback on a Rust PR.

## Repository layout

```
rust-receiving-code-review/
├── SKILL.md                                # the skill instructions
├── references/
│   ├── classifying-review-comments.md
│   ├── pushback-and-stepwise-application.md
│   └── rust-regression-traps.md
├── fixtures/                               # review-response Cargo crate pairs
│   ├── README.md
│   ├── verify.sh
│   ├── a-valid-bugfix/                     # before/ and after/
│   ├── b-send-sync/                        # safe-kept/ and blind-applied/
│   └── c-public-api/                       # safe-kept/ and blind-applied/
├── .github/
│   └── workflows/
│       └── ci.yml                          # read-only CI: metadata check + fixtures/verify.sh
├── README.md
├── LICENSE
└── .gitignore
```

## Prerequisites

- `cargo` and `rustdoc` (both ship with a standard Rust toolchain), needed to verify review claims and to run the fixture crates.
- A POSIX shell (`sh`) to run the fixture verification script.
- Code that the user has authorised the agent to execute. When execution is not authorised, the skill reports the relevant checks as `Not run`.

Optional tools:

- `cargo-clippy` (`clippy`), for lint checks (`cargo clippy --all-targets -- -D warnings`).
- `rustfmt` (`cargo fmt`), for formatting checks (`cargo fmt --check`).
- `cargo-semver-checks`, for checking public API changes, and Miri, for checking `unsafe` invariants.

The fixtures were tested with `rustc 1.85.1` / `cargo 1.85.1` / `rustdoc 1.85.1`. All fixture crates use edition 2021 and have zero dependencies.

## Running the fixture tests

From the repository root:

```sh
sh fixtures/verify.sh
```

The script gives each crate its own target directory inside a private `mktemp -d` root, so an inherited or shared `CARGO_TARGET_DIR` is never used, modified, or cleaned, and it removes that temporary root afterwards. It builds offline (`CARGO_NET_OFFLINE=true`) and allows zero compiler warnings on the checks that are expected to pass.

Each fixture is a pair of zero-dependency crates (edition 2021) with distinct `[package]` names. The two crates in a pair share the same `[lib]` name and a byte-for-byte identical `tests/contract.rs`, which the script checks with `cmp`. The contract tests are integration tests, so they compile as a separate crate and see only the public API, like a downstream user.

- **A, `a-valid-bugfix`:** models a valid bug-fix suggestion: `preview` panics when `max_bytes` falls inside a multi-byte character. `before` passes `cargo check --all-targets` but must fail `cargo test` (exit 101) with `test preview_never_splits_a_multibyte_char ... FAILED` and the UTF-8 char-boundary panic message (3 of 6 contract tests fail), which confirms the reviewer's claim. `after` applies the suggestion without changing the public signature `preview(&str, usize) -> &str`, and must pass `cargo check --all-targets`, `cargo test` (6 passed), and `RUSTDOCFLAGS="-D warnings" cargo doc --no-deps`.
- **B, `b-send-sync`:** models a suggestion to replace `Arc<Mutex<_>>` with `Rc<RefCell<_>>` to avoid atomic overhead. `safe-kept` keeps `Arc<Mutex<_>>` and must pass `cargo test` (4 contract tests, including a compile-time `Send + Sync` assertion and a four-thread test) and rustdoc with `-D warnings`. `blind-applied` uses `Rc<RefCell<_>>`: `cargo check --lib` must still pass, showing the break is silent in the library alone, while `cargo test --no-run` must fail (exit 101) with `error[E0277]` (`Rc<RefCell<BTreeMap<String, u64>>>` cannot be sent or shared between threads safely). That failure is the evidence for pushback.
- **C, `c-public-api`:** models a suggestion to change `normalize_key(key: impl AsRef<str>)` to take `&str`. `safe-kept` keeps `impl AsRef<str>` and must pass `cargo test` (3 contract tests, which pass owned `String` keys and forward `Vec<String>` keys with `.map(normalize_key)`) and rustdoc with `-D warnings`. `blind-applied` tightens the parameter to `&str`: `cargo check --lib` must still pass, while `cargo test --no-run` must fail (exit 101) with `error[E0308]: mismatched types` (``expected `&str`, found `String` ``) and `error[E0631]: type mismatch in function arguments`. That failure is the evidence for pushback.

The script treats each expected failure as an **expected fail** and only succeeds when the command exits with exactly 101 and the output contains every expected diagnostic or panic string, so a failure for a different reason is still reported as a problem.

When `cargo clippy` is installed, the script runs `cargo clippy --all-targets -- -D warnings` on the three passing crates (`a-valid-bugfix/after`, `b-send-sync/safe-kept`, and `c-public-api/safe-kept`). The deliberately broken crates are not held to the lint gate. When `cargo fmt` is installed, it runs `cargo fmt --all --check` on those same three passing crates. If either tool is missing, the script prints `SKIP` for those checks.

Running `cargo` in the fixtures generates `Cargo.lock` files. `verify.sh` records any lockfiles that already existed, removes only newly created ones when it exits or is interrupted, and restores any pre-existing `Cargo.lock` byte-for-byte if Cargo rewrote it. `**/Cargo.lock` is also listed in `.gitignore`.

Individual fixtures are described in [`fixtures/README.md`](fixtures/README.md).

## Continuous integration

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on pushes and pull requests to `main` with read-only repository permissions (`contents: read`). It checks that `SKILL.md` has valid frontmatter with non-empty `name` and `description` fields, prints the Rust toolchain, rustdoc, Clippy, and rustfmt versions, runs `sh fixtures/verify.sh`, and confirms that no `Cargo.lock` or `target/` directory is left behind. Because `verify.sh` runs the Clippy and `cargo fmt` checks itself whenever those tools are installed, they are covered by that same run on runners that have Clippy and rustfmt.

## Tested Hosts

Cross-host assistant testing: **Not yet tested**.

| Host | Status |
| --- | --- |
| Claude Code | Not yet tested |
| Cursor | Not yet tested |
| Codex | Not yet tested |
| Other `SKILL.md`-compatible agents | Not yet tested |

The fixtures were verified locally with `rustc 1.85.1` / `cargo 1.85.1` / `rustdoc 1.85.1`. `cargo clippy` and `cargo fmt` were not installed locally, so the Clippy and rustfmt checks in `verify.sh` were skipped there. No assistant-level evaluation or A/B benchmark of the skill has been run.

## Attribution

Inspired by [`skills/receiving-code-review/SKILL.md`](https://github.com/obra/superpowers/blob/main/skills/receiving-code-review/SKILL.md) in [obra/superpowers](https://github.com/obra/superpowers) (MIT licence, `Copyright (c) 2025 Jesse Vincent`). The "verify before implementing" pattern, classifying and clarifying feedback before acting, avoiding performative agreement, and reasoned technical pushback come from that skill. The Rust-specific workflow, regression traps, reference documents, and fixtures were written for this repository.

## Licence

[MIT](LICENSE). Copyright (c) 2026 innerdialogue.

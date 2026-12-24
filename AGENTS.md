# rust-receiving-code-review: agent instructions

## Purpose

This repository packages the `rust-receiving-code-review` agent skill: it evaluates and acts on code-review feedback for Rust pull requests with technical rigour, verifying each review claim with the toolchain, checking Rust regression traps, applying valid fixes one at a time, and pushing back with evidence when a suggestion is wrong.

## Repository layout

```
rust-receiving-code-review/
├── SKILL.md                  # the skill instructions (YAML frontmatter + workflow)
├── README.md                 # usage, install, prerequisites, fixture commands, attribution
├── AGENTS.md                 # this file
├── llms.txt                  # machine-readable index of the skill and reference files
├── references/               # supporting guides loaded by SKILL.md
│   ├── classifying-review-comments.md
│   ├── rust-regression-traps.md
│   └── pushback-and-stepwise-application.md
├── fixtures/                 # review-response Cargo crate pairs
│   ├── README.md             # what each fixture models
│   ├── verify.sh             # verification runner
│   ├── a-valid-bugfix/             # before/ and after/
│   ├── b-send-sync/                # safe-kept/ and blind-applied/
│   └── c-public-api/               # safe-kept/ and blind-applied/
├── .github/workflows/ci.yml  # read-only CI: SKILL.md frontmatter check + fixtures/verify.sh
├── LICENSE                   # MIT licence
└── .gitignore
```

## Verifying changes

```sh
sh fixtures/verify.sh
```

The script gives every Cargo invocation its own isolated temporary `CARGO_TARGET_DIR` inside a private `mktemp -d` root, so an inherited or shared `CARGO_TARGET_DIR` is never used, and removes that temporary directory afterwards. Cargo may generate `Cargo.lock` files; the script removes only the lockfiles newly created by the run and leaves pre-existing ones alone. Do not commit `target/` or `Cargo.lock`. Some fixtures are designed to fail, and the script passes only when those expected failures happen exactly as designed (see [`fixtures/README.md`](fixtures/README.md)).

## Rules for agents editing this repository

- Keep the `SKILL.md` YAML frontmatter valid: `name` must stay `rust-receiving-code-review` (matching the folder and repository), and `description` must stay non-empty and trigger-focused (when an agent should use the skill).
- Preserve expected-fail versus expected-pass fixture semantics:
  - Fixture A: `before` is an expected fail that confirms the reviewer's bug report, and `after` (the applied fix) must pass.
  - Fixtures B and C: `safe-kept/` must pass, while `blind-applied/` is an expected fail (`cargo test --no-run`) that is the evidence for pushback.
- Do not weaken `fixtures/verify.sh` checks to make a run pass; fix the cause instead.
- Keep CI read-only: [`.github/workflows/ci.yml`](.github/workflows/ci.yml) must keep `permissions: contents: read`, with no deploy steps or secrets.
- Preserve the licence and attribution notices in `LICENSE` and the README Attribution section.
- Use `Innerdialogue` / `innerdialogue` only for the owner or author; never add personal names, emails, or private URLs.

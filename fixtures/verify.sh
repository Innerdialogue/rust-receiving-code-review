#!/bin/sh
# Verifies the rust-receiving-code-review fixtures. POSIX sh + cargo only; offline.
# Exit 0 if every expected-pass and expected-fail check matches expectations, 1 otherwise.
# - Uses a private mktemp -d root as CARGO_TARGET_DIR for every cargo invocation,
#   so neither a caller's shared CARGO_TARGET_DIR nor the repo receives build output.
# - Records and snapshots pre-existing Cargo.lock files anywhere under fixtures/;
#   on exit/interrupt/termination removes ONLY newly generated Cargo.lock files
#   and restores any pre-existing one that Cargo rewrote, byte-for-byte.
# - Verifies that each pair shares a byte-for-byte identical tests/contract.rs.
# - An expected failure counts only if the command exits with the exact expected
#   status (101) AND its output contains every expected diagnostic / panic string.
set -eu
cd "$(dirname "$0")" || exit 1
fails=0

tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/rcr-verify.XXXXXX") || exit 1
preexisting_locks="$tmp_root/preexisting_locks"
: > "$preexisting_locks"
mkdir -p "$tmp_root/locks"

snapshot_name() {
  printf '%s' "$1" | tr '/: ' '___'
}

find . -name Cargo.lock -type f | sed 's#^\./##' | sort > "$tmp_root/found_locks"
while IFS= read -r lock; do
  [ -n "$lock" ] || continue
  printf '%s\n' "$lock" >> "$preexisting_locks"
  cp "$lock" "$tmp_root/locks/$(snapshot_name "$lock").lock"
done < "$tmp_root/found_locks"

cleanup() {
  while IFS= read -r lock; do
    [ -n "$lock" ] || continue
    saved="$tmp_root/locks/$(snapshot_name "$lock").lock"
    if [ -f "$saved" ] && ! cmp -s "$saved" "$lock"; then
      cp "$saved" "$lock"
    fi
  done < "$preexisting_locks"
  find . -name Cargo.lock -type f | sed 's#^\./##' > "$tmp_root/now_locks" 2>/dev/null || true
  while IFS= read -r lock; do
    [ -n "$lock" ] || continue
    if ! grep -qxF "$lock" "$preexisting_locks" 2>/dev/null; then
      rm -f "$lock"
    fi
  done < "$tmp_root/now_locks"
  find . -name target -type d -prune -exec rm -rf {} + 2>/dev/null || true
  rm -rf "$tmp_root"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export CARGO_NET_OFFLINE=true

has_clippy=0
if cargo clippy --version >/dev/null 2>&1; then
  has_clippy=1
fi
has_fmt=0
if cargo fmt --version >/dev/null 2>&1; then
  has_fmt=1
fi

target_for() {
  printf '%s/%s' "$tmp_root" "$(printf '%s' "$1" | tr '/: ' '___')"
}

# run_gate DIR LABEL EXPECT(pass|fail) [EXPECTED_TEXT...] -- COMMAND...
run_gate() {
  dir=$1
  label=$2
  expect=$3
  shift 3
  texts=""
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
    texts="$texts
$1"
    shift
  done
  shift
  crate_target=$(target_for "$dir")
  set +e
  out=$(cd "$dir" && CARGO_TARGET_DIR="$crate_target" "$@" 2>&1)
  code=$?
  set -e

  ok=1
  if [ "$expect" = "pass" ]; then
    [ "$code" -eq 0 ] || ok=0
  else
    [ "$code" -eq 101 ] || ok=0
  fi
  missing=""
  old_ifs=$IFS
  IFS='
'
  for t in $texts; do
    if ! printf '%s\n' "$out" | grep -qF -- "$t"; then
      ok=0
      missing="$missing [$t]"
    fi
  done
  IFS=$old_ifs

  if [ "$ok" -eq 1 ]; then
    if [ "$expect" = "pass" ]; then
      echo "OK    $label (expected pass, exit $code)"
    else
      echo "OK    $label (expected fail, exit $code, diagnostic matched)"
    fi
  else
    echo "BAD   $label (unexpected result: exit $code, expected $expect)${missing:+; missing text:$missing}"
    printf '%s\n' "$out" | sed 's/^/      /'
    fails=$((fails + 1))
  fi

  if [ "$expect" = "pass" ] && printf '%s\n' "$out" | grep -q '^warning'; then
    echo "WARN  $label produced warnings"
    fails=$((fails + 1))
  fi
}

check_parity() {
  if [ -f "$1" ] && [ -f "$2" ] && cmp -s "$1" "$2"; then
    echo "OK    $3 (identical files)"
  else
    echo "BAD   $3 (files differ or missing: $1 vs $2)"
    fails=$((fails + 1))
  fi
}

check_lib_name() {
  got=$(sed -n 's/^name = "\(.*\)"$/\1/p' "$1/Cargo.toml" | tail -n 1)
  if [ "$got" = "$2" ]; then
    echo "OK    $1 [lib] name = $2"
  else
    echo "BAD   $1 [lib] name is '$got', expected '$2'"
    fails=$((fails + 1))
  fi
}

echo "== Toolchain"
rustc --version
cargo --version

echo "== Fixture parity (shared contract tests and lib names)"
check_parity a-valid-bugfix/before/tests/contract.rs a-valid-bugfix/after/tests/contract.rs \
  "A contract tests before/after"
check_parity b-send-sync/safe-kept/tests/contract.rs b-send-sync/blind-applied/tests/contract.rs \
  "B contract tests safe-kept/blind-applied"
check_parity c-public-api/safe-kept/tests/contract.rs c-public-api/blind-applied/tests/contract.rs \
  "C contract tests safe-kept/blind-applied"
for d in before after; do check_lib_name "a-valid-bugfix/$d" rcr_a_preview; done
for d in safe-kept blind-applied; do
  check_lib_name "b-send-sync/$d" rcr_b_registry
  check_lib_name "c-public-api/$d" rcr_c_config
done

echo "== A: valid bug-fix suggestion, UTF-8 char-boundary panic (before / after)"
run_gate a-valid-bugfix/before "A before: cargo check --all-targets" pass -- cargo check --all-targets
run_gate a-valid-bugfix/before "A before: cargo test (shared contract, regression)" fail \
  'test preview_never_splits_a_multibyte_char ... FAILED' \
  "byte index 2 is not a char boundary; it is inside 'é' (bytes 1..3) of \`héllo\`" \
  'test result: FAILED. 3 passed; 3 failed' \
  -- cargo test
run_gate a-valid-bugfix/after "A after: cargo check --all-targets" pass -- cargo check --all-targets
run_gate a-valid-bugfix/after "A after: cargo test (shared contract)" pass \
  'test preview_never_splits_a_multibyte_char ... ok' \
  'test result: ok. 6 passed' -- cargo test
run_gate a-valid-bugfix/after "A after: RUSTDOCFLAGS=-D warnings cargo doc --no-deps" pass -- \
  env RUSTDOCFLAGS="-D warnings" cargo doc --no-deps

echo "== B: rejected suggestion that silently drops Send + Sync (safe-kept / blind-applied)"
run_gate b-send-sync/blind-applied "B blind-applied: cargo check --lib (library alone still compiles: the trap)" pass -- \
  cargo check --lib
run_gate b-send-sync/safe-kept "B safe-kept: cargo test (Send + Sync contract)" pass \
  'test registry_can_be_shared_across_threads ... ok' \
  'test result: ok. 4 passed' -- cargo test
run_gate b-send-sync/safe-kept "B safe-kept: RUSTDOCFLAGS=-D warnings cargo doc --no-deps" pass -- \
  env RUSTDOCFLAGS="-D warnings" cargo doc --no-deps
run_gate b-send-sync/blind-applied "B blind-applied: cargo test --no-run (Rc/RefCell suggestion)" fail \
  'error[E0277]: `Rc<RefCell<BTreeMap<String, u64>>>` cannot be sent between threads safely' \
  'error[E0277]: `Rc<RefCell<BTreeMap<String, u64>>>` cannot be shared between threads safely' \
  'the trait `Send` is not implemented' \
  'the trait `Sync` is not implemented' \
  -- cargo test --no-run

echo "== C: rejected suggestion that breaks the public API (safe-kept / blind-applied)"
run_gate c-public-api/blind-applied "C blind-applied: cargo check --lib (library alone still compiles: the trap)" pass -- \
  cargo check --lib
run_gate c-public-api/safe-kept "C safe-kept: cargo test (downstream-style contract)" pass \
  'test accepts_owned_and_borrowed_keys ... ok' \
  'test result: ok. 3 passed' -- cargo test
run_gate c-public-api/safe-kept "C safe-kept: RUSTDOCFLAGS=-D warnings cargo doc --no-deps" pass -- \
  env RUSTDOCFLAGS="-D warnings" cargo doc --no-deps
run_gate c-public-api/blind-applied "C blind-applied: cargo test --no-run (&str tightening suggestion)" fail \
  'error[E0308]: mismatched types' \
  'expected `&str`, found `String`' \
  'error[E0631]: type mismatch in function arguments' \
  'could not compile `rcr_c_config_blind_applied` (test "contract")' \
  -- cargo test --no-run

echo "== Optional tools"
OPTIONAL_DIRS="
a-valid-bugfix/after
b-send-sync/safe-kept
c-public-api/safe-kept
"
for dir in $OPTIONAL_DIRS; do
  if [ "$has_clippy" -eq 1 ]; then
    run_gate "$dir" "$dir clippy --all-targets -- -D warnings" pass -- \
      cargo clippy --all-targets -- -D warnings
  else
    echo "SKIP  $dir clippy (cargo clippy not installed)"
  fi
  if [ "$has_fmt" -eq 1 ]; then
    set +e
    out=$(cd "$dir" && cargo fmt --all --check 2>&1)
    code=$?
    set -e
    if [ "$code" -eq 0 ]; then
      echo "OK    $dir fmt --check (expected pass, exit 0)"
    else
      echo "BAD   $dir fmt --check (unexpected exit $code)"
      printf '%s\n' "$out" | sed 's/^/      /'
      fails=$((fails + 1))
    fi
  else
    echo "SKIP  $dir fmt (cargo fmt not installed)"
  fi
done

echo
if [ "$fails" -eq 0 ]; then
  echo "All fixture checks matched expectations."
  exit 0
fi
echo "$fails fixture check(s) did not match expectations."
exit 1

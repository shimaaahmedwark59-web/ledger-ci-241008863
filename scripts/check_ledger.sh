#!/usr/bin/env bash
# check_ledger.sh - the 5-phase CI Quality Gate.
# Usage: ./scripts/check_ledger.sh     (run from the repo root)
# Exit 0 = everything passed, exit 1 = at least one check failed.

failures=0

pass() {
  printf '[ OK ] %s\n' "$*"
}

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  failures=$((failures + 1))
}

# ---------------------------------------------------------------- Phase 1
check_structure() {
  local d
  printf '\n== Phase 1: Structure ==\n'

  for d in batches scripts tests/sample_batches; do
    if [[ -d "$d" ]]; then
      pass "Directory exists: $d"
    else
      fail "Missing directory: $d"
    fi
  done

  if [[ -f tests/expected_output.txt ]]; then
    pass "File exists: tests/expected_output.txt"
  else
    fail "Missing file: tests/expected_output.txt"
  fi
}

# ---------------------------------------------------------------- Phase 2
check_scripts() {
  local script first_line found=0
  printf '\n== Phase 2: Script hygiene and syntax ==\n'

  for script in scripts/*.sh; do
    [[ -e "$script" ]] || break
    found=1

    first_line=$(head -n 1 "$script")
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "Shebang OK: $script"
    else
      fail "Bad shebang in $script (found: '$first_line')"
    fi

    if [[ -x "$script" ]]; then
      pass "Executable: $script"
    else
      fail "Not executable: $script (run: chmod +x $script)"
    fi

    if bash -n "$script" 2>/dev/null; then
      pass "Syntax OK: $script"
    else
      fail "Syntax error in $script"
    fi
  done

  if (( found == 0 )); then
    fail "No .sh scripts found inside scripts/"
  fi
}

# ---------------------------------------------------------------- Phase 3
check_secrets() {
  local hits
  printf '\n== Phase 3: Secret scan ==\n'

  hits=$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ 2>/dev/null)

  if [[ -z "$hits" ]]; then
    pass "No hard-coded secrets found in batches/ or scripts/"
  else
    fail "Possible secret leak found:"
    printf '%s\n' "$hits" >&2
  fi
}

# ---------------------------------------------------------------- Phase 4
check_batches() {
  local filepath tx_id category status amount extra line_no found=0
  printf '\n== Phase 4: CSV schema validation ==\n'

  for filepath in batches/*.csv; do
    [[ -e "$filepath" ]] || break
    found=1

    if [[ -s "$filepath" ]]; then
      pass "Non-empty file: $filepath"
    else
      fail "Empty or missing file: $filepath"
      continue
    fi

    line_no=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      line_no=$((line_no + 1))

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        fail "$filepath line $line_no: expected exactly 4 columns"
        continue
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$filepath line $line_no: invalid status '$status'"
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$filepath line $line_no: invalid amount '$amount'"
      fi
    done < "$filepath"
  done

  if (( found == 0 )); then
    fail "No .csv files found inside batches/"
  fi
}

# ---------------------------------------------------------------- Phase 5
check_functional_test() {
  local diff_output
  printf '\n== Phase 5: Automated functional test (diff -u) ==\n'

  if diff_output=$(diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt); then
    pass "Generated report matches tests/expected_output.txt"
  else
    fail "Generated report differs from tests/expected_output.txt"
    printf '%s\n' "$diff_output" >&2
  fi
}

# ---------------------------------------------------------------- main
printf '=== Payment Ledger CI Quality Gate ===\n'

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

printf '\n'
if (( failures == 0 )); then
  printf 'RESULT: ALL CHECKS PASSED!\n'
  exit 0
else
  printf 'RESULT: %s CHECK(S) FAILED!\n' "$failures" >&2
  exit 1
fi

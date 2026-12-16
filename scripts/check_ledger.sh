#!/usr/bin/env bash

# Global failure counter updated by each check function
failures=0

# 1. Verify required directories and test output file exist
check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ ! -d "$dir" ]]; then
      echo "[FAIL] Missing required directory: $dir"
      (( failures++ ))
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Missing required file: tests/expected_output.txt"
    (( failures++ ))
  fi
}

# 2. Verify all scripts have a valid shebang, execute permission, and valid syntax
check_scripts() {
  local script
  local first_line

  for script in scripts/*.sh; do
    if [[ ! -f "$script" ]]; then
      echo "[FAIL] No shell scripts found in scripts/"
      (( failures++ ))
      return
    fi

    IFS= read -r first_line < "$script"
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] $script must start with #!/usr/bin/env bash or #!/bin/bash"
      (( failures++ ))
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] $script is not executable"
      (( failures++ ))
    fi

    if ! bash -n "$script"; then
      echo "[FAIL] Syntax error in $script"
      (( failures++ ))
    fi
  done
}

# 3. Scan batches/ and scripts/ for leaked secret patterns
check_secrets() {
  local matches
  if matches=$(grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/); then
    echo "[FAIL] Secret leak detected:"
    echo "$matches"
    (( failures++ ))
  fi
}

# 4. Validate every CSV file in batches/ is non-empty and has valid 4-column rows
check_batches() {
  local csv_file
  local line_num
  local tx_id category status amount extra

  for csv_file in batches/*.csv; do
    if [[ ! -s "$csv_file" ]]; then
      echo "[FAIL] Batch file is missing or empty: $csv_file"
      (( failures++ ))
      continue
    fi

    line_num=0
    while IFS=, read -r tx_id category status amount extra; do
      (( line_num++ ))

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] $csv_file line $line_num: must have exactly 4 columns"
        (( failures++ ))
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $csv_file line $line_num: invalid status '$status'"
        (( failures++ ))
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $csv_file line $line_num: invalid amount '$amount'"
        (( failures++ ))
      fi
    done < "$csv_file"
  done
}

# 5. Compare generate_ledger.sh output on sample data against expected output
check_functional_test() {
  local diff_output
  if ! diff_output=$(diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt); then
    echo "[FAIL] Functional test output does not match tests/expected_output.txt"
    echo "$diff_output"
    (( failures++ ))
  fi
}

# Run all 5 checks
check_structure
check_scripts
check_secrets
check_batches
check_functional_test

# Print final summary and exit with 0 on pass or 1 on failure
if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi

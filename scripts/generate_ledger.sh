#!/usr/bin/env bash

# Use the first argument as the target folder, or default to "batches"
target_dir="${1:-batches}"

maintainer_id="241008814"
high_value_limit=700
# CARD_NUMBER=TEST_ONLY_NOT_A_REAL_CARD

# Verify the target directory exists
if [[ ! -d "$target_dir" ]]; then
  echo "Error: Directory '$target_dir' does not exist." >&2
  exit 1
fi

# Enable nullglob so an empty folder does not leave a literal "*.csv" string
shopt -s nullglob
csv_files=("$target_dir"/*.csv)
shopt -u nullglob

# Verify at least one CSV file was found
if (( ${#csv_files[@]} == 0 )); then
  echo "Error: No .csv files found in '$target_dir'." >&2
  exit 1
fi

# Initialize global counters to 0
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

# Declare associative arrays to store totals per category
declare -A cat_tx
declare -A cat_approved
declare -A cat_issues

# Loop over each CSV file in the directory
for filepath in "${csv_files[@]}"; do
  # Read each row line by line using comma as the delimiter
  while IFS=, read -r tx_id category status amount; do
    # Skip blank lines
    if [[ -z "$tx_id" ]]; then
      continue
    fi

    # Ensure every category key starts with 0 if not seen yet
    cat_tx["$category"]="${cat_tx["$category"]:-0}"
    cat_approved["$category"]="${cat_approved["$category"]:-0}"
    cat_issues["$category"]="${cat_issues["$category"]:-0}"

    # Count total transactions overall and per category
    (( total_tx++ ))
    (( cat_tx["$category"]++ ))

    # Update approved volume or flagged/declined issue counts
    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$(( approved_volume + amount ))
      cat_approved["$category"]=$(( cat_approved["$category"] + amount ))
    elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      (( total_issues++ ))
      (( cat_issues["$category"]++ ))
    fi

    # Check if the transaction amount exceeds the high-value limit
    if (( amount > high_value_limit )); then
      (( high_value_tx++ ))
    fi
  done < "$filepath"
done

# Print the main audit summary
echo "# Payment Ledger Audit Report"
echo "- Maintainer ID: $maintainer_id"
echo "- Total Transactions: $total_tx"
echo "- Approved Volume: \$$approved_volume"
echo "- Flagged or Declined: $total_issues"
echo "- High-Value Transactions (>$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"

# Print each category breakdown and sort alphabetically
for category in "${!cat_tx[@]}"; do
  tx_count="${cat_tx["$category"]:-0}"
  approved_amt="${cat_approved["$category"]:-0}"
  issue_count="${cat_issues["$category"]:-0}"

  if (( issue_count > 0 )); then
    badge="[REVIEW]"
  else
    badge="[CLEAR]"
  fi

  echo "- $category: $tx_count transactions (\$$approved_amt approved, $issue_count issues) $badge"
done | sort

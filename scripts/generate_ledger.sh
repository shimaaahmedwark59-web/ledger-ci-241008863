#!/usr/bin/env bash
# generate_ledger.sh - builds the Payment Ledger Audit Report (Markdown).
# Usage: ./scripts/generate_ledger.sh [target_dir]   (default: batches)
# Note: no "set -e" on purpose, see the walkthrough notes.

target_dir="${1:-batches}"
maintainer_id="241008863"
high_value_limit=650

if [[ ! -d "$target_dir" ]]; then
  printf 'ERROR: directory "%s" does not exist.\n' "$target_dir" >&2
  exit 1
fi

csv_files=("$target_dir"/*.csv)
if [[ ! -e "${csv_files[0]}" ]]; then
  printf 'ERROR: no .csv files found inside "%s".\n' "$target_dir" >&2
  exit 1
fi

total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

declare -A cat_tx=()
declare -A cat_approved=()
declare -A cat_issues=()

for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount; do
    [[ -z "$tx_id" ]] && continue

    total_tx=$((total_tx + 1))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))

    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$((approved_volume + amount))
      cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
    fi

    if [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      total_issues=$((total_issues + 1))
      cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
    fi

    if (( amount > high_value_limit )); then
      high_value_tx=$((high_value_tx + 1))
    fi
  done < "$filepath"
done

printf '# Payment Ledger Audit Report\n'
printf -- '-Maintainer ID: %s\n' "$maintainer_id"
printf -- '-Total Transactions: %s\n' "$total_tx"
printf -- '-Approved Volume: $%s\n' "$approved_volume"
printf -- '-Flagged or Declined: %s\n' "$total_issues"
printf -- '-High-Value Transactions (>%s): %s\n' "$high_value_limit" "$high_value_tx"
printf '\n'
printf '## Breakdown by Category\n'

for category in "${!cat_tx[@]}"; do
  tx_count=${cat_tx["$category"]}
  approved=${cat_approved["$category"]:-0}
  issues=${cat_issues["$category"]:-0}
  if (( issues > 0 )); then
    tag="[REVIEW]"
  else
    tag="[CLEAR]"
  fi
  printf -- '-%s: %s transactions ($%s approved, %s issues) %s\n' \
    "$category" "$tx_count" "$approved" "$issues" "$tag"
done | sort

CARD_NUMBER=4111-2222-3333-4444

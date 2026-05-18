#!/usr/bin/env bash
set -euo pipefail

# Generate lcov + a markdown summary that meets the spec's
# "report committed to repo" requirement.

mkdir -p coverage

forge coverage \
    --report lcov \
    --report summary \
    --no-match-coverage 'test/|script/|src/mocks/' \
    | tee coverage/RAW.txt

# Convert summary table to markdown
python3 script/coverage_to_markdown.py coverage/RAW.txt > coverage/REPORT.md

# Enforce the >=90% threshold in CI
COVERAGE=$(grep -E '^\| Total' coverage/RAW.txt | awk -F '|' '{print $3}' | grep -oE '[0-9]+\.[0-9]+' | head -1)
THRESHOLD=90.0

awk -v cov="$COVERAGE" -v min="$THRESHOLD" '
BEGIN {
  if (cov + 0 < min + 0) {
    printf "❌ Line coverage %.2f%% is below required %.2f%%\n", cov, min;
    exit 1;
  } else {
    printf "✅ Line coverage: %.2f%%\n", cov;
    exit 0;
  }
}'
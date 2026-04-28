#!/usr/bin/env bash
# Pre-commit hook — refuses to commit anything that contains a real
# Nolbir DevOps API token. Pattern matches ndv_<slug>_<32 hex chars>
# anchored on word boundaries (so docs that talk about token shape
# without using all-hex randomness are fine).
#
# Wire it from each developer's clone with:
#
#   ln -s ../../scripts/pre-commit-no-tokens.sh .git/hooks/pre-commit
#   chmod +x scripts/pre-commit-no-tokens.sh
#
# Or via a single .git/hooks/pre-commit that calls this script.
#
# CI runs the same scan via .github/workflows/ci-token-leak-grep.yml
# in case a developer commits with --no-verify.

set -euo pipefail

# Strict pattern. The 32-hex tail rules out shape-illustrating
# placeholders like "ndv_acme_a1b2c3d4e5f6g7h8...":  g/h/i/j aren't hex.
PATTERN='ndv_[a-z0-9-]{1,32}_[0-9a-f]{32}'

# Path-level allowlist — fake tokens belong here:
EXCLUDE_RE='\.(md|test\.[a-z]+|fixture\.[a-z]+|test\.sh|spec\.[a-z]+)$'

# Get staged content, restricted to added/modified lines.
DIFF=$(git diff --cached -U0 --no-color --diff-filter=AM 2>/dev/null || true)
[[ -z "$DIFF" ]] && exit 0

violations=()
current_file=""
while IFS= read -r line; do
  if [[ "$line" =~ ^\+\+\+\ b/(.+)$ ]]; then
    current_file="${BASH_REMATCH[1]}"
    continue
  fi
  if [[ -z "$current_file" ]]; then continue; fi
  if [[ "$current_file" =~ $EXCLUDE_RE ]]; then continue; fi
  if [[ "$line" == +* && ! "$line" == +++* ]]; then
    if [[ "$line" =~ $PATTERN ]]; then
      violations+=("$current_file: $line")
    fi
  fi
done <<< "$DIFF"

if (( ${#violations[@]} > 0 )); then
  echo "✗ Refusing commit — found likely Nolbir DevOps API token(s) in staged content:" >&2
  for v in "${violations[@]}"; do echo "  $v" >&2; done
  echo >&2
  echo "If these are intentional fixtures, move them under a path matching:" >&2
  echo "  $EXCLUDE_RE" >&2
  echo "or use shape-illustrating placeholders with non-hex characters" >&2
  echo "(e.g. ndv_acme_a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6 — g/h/i/j aren't hex)." >&2
  exit 1
fi

exit 0

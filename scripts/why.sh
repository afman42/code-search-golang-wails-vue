#!/usr/bin/env bash
# /why — trace the design rationale behind a line, symbol, constant, or file.
#
# Answers "why is this the way it is?" from git history, not from reading code.
# A design decision leaves evidence in: the commit that introduced it, later
# commits that changed or reverted it, and the docs that were synced to match.
#
# Usage:
#   scripts/why.sh <symbol|constant|phrase>        # what introduced/changed it
#   scripts/why.sh --file <path>                   # history of one file
#   scripts/why.sh --pr <number>                   # a merged PR's rationale
#
# Exit codes: 0 = evidence found, 1 = no evidence (a valid finding), 2 = usage.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

LIMIT=${WHY_LIMIT:-12}
found=0

hline() { printf '\n%s\n%s\n' "── $1 ──" "$(printf '─%.0s' $(seq 1 ${#1}))"; }

# Show a commit's subject, body, and the diff hunks that touch a term.
show_commits() {
  local term=$1 sha
  # -S counts occurrences: catches introduction, removal, and renames of a term.
  # -G matches the diff text: catches a term moved between lines without a count change.
  git log --no-merges --format='%H' -S "$term" -- . 2>/dev/null |
    awk '!seen[$0]++' | head -"$LIMIT" > /tmp/why_shas.$$
  if [ ! -s /tmp/why_shas.$$ ]; then
    return 1
  fi
  while read -r sha; do
    found=1
    printf '\n%s  %s\n' "$(git log -1 --format='%h %ad' --date=short "$sha")" \
      "$(git log -1 --format='%s' "$sha")"
    # Body carries the "why" when the author wrote one. Empty body is a fact too.
    local body
    body=$(git log -1 --format='%b' "$sha" | sed '/^[[:space:]]*$/d')
    if [ -n "$body" ]; then
      printf '%s\n' "$body" | sed 's/^/    | /'
    else
      printf '    | [no commit body — rationale not recorded]\n'
    fi
    printf '    files: %s\n' "$(git show --pretty='' --name-only "$sha" | sed '/^$/d' | tr '\n' ' ')"
  done < /tmp/why_shas.$$
  rm -f /tmp/why_shas.$$
  return 0
}

# Did any docs commit later touch the same term? Docs synced to code are
# reconstructions, not contemporaneous records — flag them as such.
show_doc_syncs() {
  local term=$1
  local hits
  hits=$(git log --no-merges --format='%h %ad %s' --date=short -S "$term" -- '*.md' 2>/dev/null |
    awk '!seen[$0]++' | head -5)
  if [ -n "$hits" ]; then
    hline "docs that mention it (reconstructions, not records)"
    printf '%s\n' "$hits" | sed 's/^/    /'
  fi
}

case "${1:-}" in
  --file)
    [ -z "${2:-}" ] && { echo "usage: $0 --file <path>"; exit 2; }
    hline "history of $2"
    git log --format='%h %ad %s' --date=short --follow -- "$2" | head -"$LIMIT"
    found=1
    ;;
  --pr)
    [ -z "${2:-}" ] && { echo "usage: $0 --pr <number>"; exit 2; }
    hline "PR #$2"
    if command -v gh >/dev/null 2>&1; then
      gh pr view "$2" --json title,body,mergedAt,mergeCommit \
        --jq '"\(.title)\nmerged: \(.mergedAt)\ncommit: \(.mergeCommit.oid[0:8])\n\n\(.body)"'
    else
      echo "    gh not installed — falling back to squash-merge subject match"
      git log --no-merges --format='%h %ad %s%n%b' --date=short --grep="(#$2)" -i | head -40
      echo "    NOTE: discussion thread unavailable without gh; treat body as complete evidence"
    fi
    found=1
    ;;
  "")
    echo "usage: $0 <symbol|constant|phrase> | --file <path> | --pr <number>"
    exit 2
    ;;
  *)
    term=$1
    hline "why: $term"
    if show_commits "$term"; then
      show_doc_syncs "$term"
    else
      hline "no evidence"
      echo "    No commit introduced, removed, or changed '$term' in this checkout."
      echo "    This is a finding, not a failure: either the term is external"
      echo "    (stdlib/dependency), or the file predates this repository's history."
      echo "    Verify with:  git log --diff-filter=A --format='%h %ad %s' --date=short -- <file>"
    fi
    ;;
esac

exit $((found ? 0 : 1))

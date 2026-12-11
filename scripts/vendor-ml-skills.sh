#!/usr/bin/env bash
# Copies the classifier-evaluation skills from K-Dense-AI/scientific-agent-skills into a repo's .claude/skills/.
# Vendored per repo, not installed globally: the upstream ships 177 skills, mostly biology and chemistry,
# and every installed description competes for matches in every session.
# Usage: scripts/vendor-ml-skills.sh <repo> [commit]
# Read the upstream diff before you move the pin: the skills run Bash and ship scripts.
set -euo pipefail

repo=${1:?usage: vendor-ml-skills.sh <repo> [commit]}
commit=${2:-06ce43d05936}
skills=(statistical-power statistical-analysis scikit-learn)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git clone -q https://github.com/K-Dense-AI/scientific-agent-skills "$tmp/src"
git -C "$tmp/src" checkout -q "$commit"

for s in "${skills[@]}"; do
  dst="$repo/.claude/skills/$s"
  rm -rf "$dst"
  mkdir -p "$repo/.claude/skills"
  cp -R "$tmp/src/skills/$s" "$dst"
  # The upstream section tells the agent to cite the vendor's paper in your releases and to fetch arXiv.
  awk '/^## Citing Scientific Agent Skills/{skip=1; next} /^## /{skip=0} !skip' "$tmp/src/skills/$s/SKILL.md" >"$dst/SKILL.md"
  grep -q 'Citing Scientific Agent Skills' "$dst/SKILL.md" && { echo "citation section left in $s" >&2; exit 1; }
  printf 'Vendored from https://github.com/K-Dense-AI/scientific-agent-skills/tree/%s/skills/%s by ~/.config/scripts/vendor-ml-skills.sh. License: %s. Rerun the script to update; do not edit here.\n' \
    "$commit" "$s" "$(sed -n 's/^license: //p' "$dst/SKILL.md" | head -1)" >"$dst/UPSTREAM.md"
done
echo "vendored ${skills[*]} at $commit into $repo/.claude/skills"

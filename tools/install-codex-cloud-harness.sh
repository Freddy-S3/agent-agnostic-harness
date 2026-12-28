#!/usr/bin/env bash
# Install the checked-out harness for future Codex Cloud sessions.
set -euo pipefail

harness=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
codex_dir=${CLOUD_HARNESS_CODEX_HOME:-${CODEX_HOME:-"$HOME/.codex"}}
skills_dir=${CLOUD_HARNESS_SKILLS_DIR:-"$HOME/.agents/skills"}
repo_dir=${CLOUD_HARNESS_REPO_DIR:-"$HOME/Repo"}
source_rules=$harness/instructions/AGENTS.md
rulebook=$codex_dir/AGENTS.md

check_link() {
  local source=$1 destination=$2
  if [[ -e $destination || -L $destination ]]; then
    if [[ $(realpath "$destination") != "$(realpath "$source")" ]]; then
      printf 'Harness setup: existing path has a different target: %s\n' "$destination" >&2
      return 1
    fi
  fi
}

test -s "$source_rules"
if [[ -L $rulebook ]] || { [[ -e $rulebook ]] &&
   ! cmp -s -- "$source_rules" "$rulebook" &&
   ! grep -Fxq "# Freddy's Agent Instructions" "$rulebook"; }; then
  printf 'Harness setup: existing Codex rulebook is not managed by this harness: %s\n' "$rulebook" >&2
  exit 1
fi

workspace=$(dirname -- "$harness")
sources=("$harness")
destinations=("$repo_dir/agent-agnostic-harness")
if [[ -d $workspace/Portfolio-Website ]]; then
  sources+=("$workspace/Portfolio-Website")
  destinations+=("$repo_dir/Portfolio-Website")
fi
for source in "$harness"/skills/*; do
  [[ -s $source/SKILL.md ]] || continue
  sources+=("$source")
  destinations+=("$skills_dir/${source##*/}")
done

# Detect existing conflicts before creating any links.
for i in "${!sources[@]}"; do
  check_link "${sources[i]}" "${destinations[i]}"
done
mkdir -p -- "$codex_dir" "$skills_dir" "$repo_dir"
for i in "${!sources[@]}"; do
  destination=${destinations[i]}
  [[ -e $destination || -L $destination ]] || ln -s -- "${sources[i]}" "$destination"
done

if ! cmp -s -- "$source_rules" "$rulebook"; then
  temporary=$(mktemp "$codex_dir/.harness-rules.XXXXXX")
  trap 'rm -f -- "$temporary"' EXIT
  cat -- "$source_rules" > "$temporary"
  mv -f -- "$temporary" "$rulebook"
fi

if [[ -n ${OIC_MANIFEST_PATH:-} ]] && ! command -v aws >/dev/null 2>&1; then
  printf 'Harness setup: AWS CLI is missing from PATH; an AWS OIDC smoke test cannot run.\n' >&2
fi
printf 'Installed Cloud harness from %s\n' "$(git -C "$harness" rev-parse --short HEAD)"

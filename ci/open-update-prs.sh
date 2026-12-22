#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

outdated_file=".ci/update-check/outdated.txt"
check_json=".ci/update-check/version-check.json"

if [[ ! -f "$outdated_file" || ! -f "$check_json" ]]; then
  printf 'error: run ci/check-updates.sh before ci/open-update-prs.sh\n' >&2
  exit 1
fi

if [[ ! -s "$outdated_file" ]]; then
  printf 'No package updates found.\n'
  exit 0
fi

base_branch="${BASE_BRANCH:-${GITHUB_REF_NAME:-master}}"
update_limit="${UPDATE_LIMIT:-10}"
git_author_name="${GIT_AUTHOR_NAME:-cachyos-update-bot}"
git_author_email="${GIT_AUTHOR_EMAIL:-cachyos-update-bot@users.noreply.github.com}"

export GIT_AUTHOR_NAME="$git_author_name"
export GIT_AUTHOR_EMAIL="$git_author_email"
export GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-$git_author_name}"
export GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-$git_author_email}"

git config user.name "$git_author_name"
git config user.email "$git_author_email"
git config --global --add safe.directory "$repo_root"

git fetch origin "$base_branch"

mkdir -p .ci/pr-bodies
: >.ci/update-check/update-failures.txt

find_update_pr() {
  # An open PR targeting another base still prevents us from overwriting its branch.
  gh pr list --head "$1" --state open \
    --json number,isCrossRepository \
    --jq 'map(select(.isCrossRepository == false)) | .[0].number // empty'
}

# Print why a bot PR needs a human, or nothing if it can be merged automatically.
manual_review_reason() {
  local number="$1" pkg="$2" branch="$3" pr="$4"
  local reason reviews closed_prs closed_pr closed_by

  # Only merge when the risk scan in render-pr-body.sh explicitly came back clean.
  reason="$(jq -r '
    if any(.labels[]; .name | ascii_downcase == "hold") then "it has the hold label"
    elif (.body // "" | contains("- none detected by static diff scan") | not) then "it has risk flags"
    else empty end
  ' <<<"$pr")" || return 1
  if [[ -n "$reason" ]]; then
    printf '%s\n' "$reason"
    return 0
  fi

  if [[ -f "$pkg/.update-hook.sh" ]] && grep -q 'sync-from-aur\.sh' "$pkg/.update-hook.sh"; then
    printf 'it copies values from the AUR\n'
    return 0
  fi

  # Use each reviewer's latest verdict; plain comments do not change it.
  reviews="$(gh api --paginate --slurp "repos/{owner}/{repo}/pulls/$number/reviews?per_page=100")" || return 1
  reason="$(jq -r '
    add // []
    | map(select(.state == "APPROVED" or .state == "CHANGES_REQUESTED" or .state == "DISMISSED"))
    | group_by(.user.login)
    | if any(.[]; last.state == "CHANGES_REQUESTED") then "changes were requested" else empty end
  ' <<<"$reviews")" || return 1
  if [[ -n "$reason" ]]; then
    printf '%s\n' "$reason"
    return 0
  fi

  # A person closing an earlier PR for this version rejected it. The bot itself
  # only closes superseded PRs, which must not block the version later on.
  closed_prs="$(gh pr list --head "$branch" --state closed --limit 100 \
    --json number,state,isCrossRepository \
    --jq '.[] | select(.state == "CLOSED" and .isCrossRepository == false) | .number')" || return 1
  for closed_pr in $closed_prs; do
    closed_by="$(gh api "repos/{owner}/{repo}/issues/$closed_pr" --jq '.closed_by.login // "unknown"')" || return 1
    if [[ "$closed_by" != "github-actions[bot]" ]]; then
      printf 'this version was rejected in #%s\n' "$closed_pr"
      return 0
    fi
  done
}

merge_update_pr() {
  local number="$1" pkg="$2" branch="$3" expected_sha="${4:-}"
  local pr reason

  [[ "${AUTO_MERGE:-false}" == "true" ]] || return 0

  # Verify the PR author's GitHub login. The updater pushes a single commit,
  # so leave PRs with follow-up commits for manual review.
  pr="$(gh api "repos/{owner}/{repo}/pulls/$number")" || return 1
  if ! jq -e --arg base "$base_branch" --arg head "$branch" '
    .user.login == "github-actions[bot]" and .state == "open" and .draft == false
    and .commits == 1 and .head.repo.id == .base.repo.id
    and .base.ref == $base and .head.ref == $head
  ' <<<"$pr" >/dev/null; then
    printf 'Skipping auto-merge for PR #%s\n' "$number"
    return 0
  fi

  reason="$(manual_review_reason "$number" "$pkg" "$branch" "$pr")" || return 1
  if [[ -n "$reason" ]]; then
    printf 'Leaving PR #%s for manual review: %s\n' "$number" "$reason"
    return 0
  fi

  # Pin new PRs to the commit we pushed and retries to the head we just checked.
  if [[ -z "$expected_sha" ]]; then
    expected_sha="$(jq -er '.head.sha' <<<"$pr")" || return 1
  fi
  printf 'Squash merging PR #%s (%s)\n' "$number" "$branch"
  gh pr merge "$number" --squash --match-head-commit "$expected_sha"
}

close_superseded_update_prs() {
  local pkg="$1"
  local current_branch="$2"
  local new_version="$3"
  local current_pr_number="$4"
  local pr_limit="${SUPERSEDED_PR_LIMIT:-200}"
  local open_prs_json
  local replacement
  local pr
  local superseded_prs=()

  if [[ -n "$current_pr_number" ]]; then
    replacement="#${current_pr_number}"
  else
    replacement="$current_branch"
  fi

  if ! open_prs_json="$(
    gh pr list \
      --state open \
      --limit "$pr_limit" \
      --json number,headRefName,title
  )"; then
    printf 'warning: unable to list open PRs while checking superseded updates for %s\n' "$pkg" >&2
    return 0
  fi

  mapfile -t superseded_prs < <(
    jq -r \
      --arg pkg "$pkg" \
      --arg current_branch "$current_branch" \
      '.[] | select(.headRefName != $current_branch) | select(.headRefName | startswith("bot/update/")) | select(.title | startswith($pkg + ": update to ")) | [.number, .headRefName] | @tsv' \
      <<<"$open_prs_json"
  )

  for pr in "${superseded_prs[@]}"; do
    local pr_number="${pr%%$'\t'*}"
    local pr_branch="${pr#*$'\t'}"

    printf 'Closing superseded PR #%s for %s from branch %s\n' "$pr_number" "$pkg" "$pr_branch"
    if ! gh pr close "$pr_number" \
      --comment "Superseded by ${replacement} for ${pkg} ${new_version}." \
      --delete-branch; then
      printf 'warning: failed to close superseded PR #%s for %s\n' "$pr_number" "$pkg" >&2
    fi
  done
}

reset_to_base() {
  git checkout -B "$base_branch" "origin/$base_branch"
  git reset --hard "origin/$base_branch"
}

publish_failed() {
  printf 'publish failed: %s\n' "$1" >>.ci/update-check/update-failures.txt
  printf 'Publishing update failed for %s\n' "$1" >&2
  reset_to_base
}

merge_failures=0
merge_failed() {
  merge_failures=$((merge_failures + 1))
  printf 'merge failed: %s (#%s)\n' "$1" "$2" >>.ci/update-check/update-failures.txt
  printf 'Could not merge PR #%s for %s\n' "$2" "$1" >&2
}

count=0
while IFS= read -r pkg; do
  [[ -n "$pkg" ]] || continue
  if ((count >= update_limit)); then
    printf 'Reached UPDATE_LIMIT=%s\n' "$update_limit"
    break
  fi

  old_version="$(jq -r --arg pkg "$pkg" '.[] | select(.pkgbase == $pkg) | .local_version' "$check_json" | tail -n1)"
  new_version="$(jq -r --arg pkg "$pkg" '.[] | select(.pkgbase == $pkg) | .upstream_version' "$check_json" | tail -n1)"
  safe_version="$(printf '%s' "$new_version" | tr -c 'A-Za-z0-9._-' '-')"
  branch="bot/update/${pkg}-${safe_version}"

  pr_number="$(find_update_pr "$branch")" || { publish_failed "$pkg"; continue; }
  if [[ -n "$pr_number" ]]; then
    printf 'PR #%s is already open for %s\n' "$pr_number" "$pkg"
    merge_update_pr "$pr_number" "$pkg" "$branch" || merge_failed "$pkg" "$pr_number"
    continue
  fi

  printf 'Updating %s: %s -> %s\n' "$pkg" "$old_version" "$new_version"

  git checkout -B "$branch" "origin/$base_branch"
  git reset --hard "origin/$base_branch"

  if ! ci/update-one.sh "$pkg"; then
    printf 'update failed: %s\n' "$pkg" >>.ci/update-check/update-failures.txt
    printf 'Update failed for %s\n' "$pkg" >&2
    reset_to_base
    continue
  fi

  if git diff --quiet -- "$pkg"; then
    printf 'No diff after update for %s\n' "$pkg"
    reset_to_base
    continue
  fi

  body_file=".ci/pr-bodies/${pkg}.md"
  ci/render-pr-body.sh "$pkg" "$old_version" "$new_version" >"$body_file"

  git add "$pkg/PKGBUILD" "$pkg/.SRCINFO"
  git commit -m "${pkg}: update to ${new_version}"
  # No open PR uses this branch (checked above), so a leftover one can be overwritten.
  git push --force origin "$branch" || { publish_failed "$pkg"; continue; }

  pr_number="$(find_update_pr "$branch")" || { publish_failed "$pkg"; continue; }
  if [[ -n "$pr_number" ]]; then
    gh pr edit "$pr_number" \
      --title "${pkg}: update to ${new_version}" \
      --body-file "$body_file" \
      --base "$base_branch" || { publish_failed "$pkg"; continue; }
  else
    pr_url="$(gh pr create \
      --title "${pkg}: update to ${new_version}" \
      --body-file "$body_file" \
      --base "$base_branch" \
      --head "$branch")" || { publish_failed "$pkg"; continue; }
    printf '%s\n' "$pr_url"
    pr_number="${pr_url##*/}"
    count=$((count + 1))
  fi

  close_superseded_update_prs "$pkg" "$branch" "$new_version" "$pr_number"
  merge_update_pr "$pr_number" "$pkg" "$branch" "$(git rev-parse HEAD)" || merge_failed "$pkg" "$pr_number"
done <"$outdated_file"

reset_to_base

if ((merge_failures > 0)); then
  printf 'error: %s pull request(s) could not be merged\n' "$merge_failures" >&2
  exit 1
fi

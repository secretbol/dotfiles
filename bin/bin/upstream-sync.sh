#!/usr/bin/env bash
# upstream-sync.sh — Bring the new commits of 1995parham/dotfiles into this fork.
#
# In the dotfiles repo ($DOTFILES_DIR, default: ~/dotfiles) this script:
#   1. checks that the working tree is clean and that main is checked out,
#   2. adds the "upstream" remote when it is missing,
#   3. fetches origin and upstream, and fast-forwards main to origin/main,
#   4. lists the upstream commits that main does not have,
#   5. merges upstream/main with a merge commit (never a rebase: the
#      scripts/lib subtree merges do not survive a rebase),
#   6. and pushes main to origin (asks first, unless -y).
#
# Usage:
#   upstream-sync.sh [options] [dotfiles-dir]
#
# Options:
#   -n, --dry-run   Only list the new upstream commits; do not merge or push.
#   -y, --yes       Push without a prompt.
#   --no-push       Merge, but do not push.
#   -h, --help      Show this help.
#
# When the merge has conflicts, the script stops and leaves the merge open:
# fix the files and run `git commit`, or run `git merge --abort`.

set -euo pipefail

UPSTREAM_URL=${UPSTREAM_URL:-"git@github.com:1995parham/dotfiles.git"}
BRANCH=${BRANCH:-main}

if [[ -t 1 ]]; then
    C_RESET=$'\e[0m' C_BOLD=$'\e[1m' C_DIM=$'\e[2m'
    C_GREEN=$'\e[32m' C_RED=$'\e[31m' C_YELLOW=$'\e[33m' C_BLUE=$'\e[34m'
else
    C_RESET='' C_BOLD='' C_DIM='' C_GREEN='' C_RED='' C_YELLOW='' C_BLUE=''
fi

info() { printf '%s==>%s %s\n' "$C_BLUE$C_BOLD" "$C_RESET" "$*"; }
ok() { printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
err() { printf '%serror:%s %s\n' "$C_RED$C_BOLD" "$C_RESET" "$*" >&2; }

usage() {
    sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

dry_run=0
assume_yes=0
push=1
repo=${DOTFILES_DIR:-"$HOME/dotfiles"}

while [[ $# -gt 0 ]]; do
    case "$1" in
    -n | --dry-run) dry_run=1 ;;
    -y | --yes) assume_yes=1 ;;
    --no-push) push=0 ;;
    -h | --help) usage 0 ;;
    -*)
        err "unknown option: $1"
        usage 1
        ;;
    *) repo=$1 ;;
    esac
    shift
done

cd "$repo" || {
    err "no such directory: $repo"
    exit 1
}
git rev-parse --is-inside-work-tree &>/dev/null || {
    err "$repo is not a git repository"
    exit 1
}

# ---------------------------------------------------------------------------- #
# Checks
# ---------------------------------------------------------------------------- #
current=$(git symbolic-ref --short -q HEAD || true)
if [[ "$current" != "$BRANCH" ]]; then
    err "checked out branch is '${current:-detached HEAD}', not '$BRANCH'"
    exit 1
fi

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    err "the working tree has changes; commit or stash them first"
    git status --short --untracked-files=no >&2
    exit 1
fi

if ! git remote get-url upstream &>/dev/null; then
    info "Adding the upstream remote: $UPSTREAM_URL"
    git remote add upstream "$UPSTREAM_URL"
fi

# ---------------------------------------------------------------------------- #
# Fetch
# ---------------------------------------------------------------------------- #
info "Fetching origin and upstream"
git fetch --quiet origin
git fetch --quiet upstream

if git rev-parse -q --verify "origin/$BRANCH" >/dev/null; then
    behind=$(git rev-list --count "HEAD..origin/$BRANCH")
    if ((behind > 0)); then
        if ((dry_run)); then
            warn "$BRANCH is $behind commit(s) behind origin/$BRANCH"
        elif git merge --ff-only --quiet "origin/$BRANCH"; then
            ok "fast-forwarded $BRANCH to origin/$BRANCH ($behind commit(s))"
        else
            err "$BRANCH and origin/$BRANCH diverged; run 'git pull --no-rebase' first"
            exit 1
        fi
    fi
fi

# ---------------------------------------------------------------------------- #
# Merge
# ---------------------------------------------------------------------------- #
count=$(git rev-list --count "HEAD..upstream/$BRANCH")
if ((count == 0)); then
    ok "$BRANCH already has every commit of upstream/$BRANCH"
    exit 0
fi

info "$count new commit(s) on upstream/$BRANCH:"
git --no-pager log --oneline --no-decorate "HEAD..upstream/$BRANCH" | sed 's/^/    /'

if ((dry_run)); then
    printf '%s(dry run: nothing merged)%s\n' "$C_DIM" "$C_RESET"
    exit 0
fi

before=$(git rev-parse HEAD)
info "Merging upstream/$BRANCH"
if ! git merge --no-edit --quiet "upstream/$BRANCH"; then
    err "the merge has conflicts:"
    git diff --name-only --diff-filter=U | sed 's/^/    /' >&2
    printf "fix them and run 'git commit', or run 'git merge --abort'\n" >&2
    exit 1
fi
git --no-pager diff --stat "$before" HEAD | tail -n 1 | sed 's/^/   /'
ok "merged"

# ---------------------------------------------------------------------------- #
# Push
# ---------------------------------------------------------------------------- #
if ((! push)); then
    warn "not pushed (--no-push); run 'git push' when ready"
    exit 0
fi

if ((! assume_yes)); then
    read -r -p "Push $BRANCH to origin ($(git remote get-url origin))? [y/N] " answer
    if [[ ! "$answer" =~ ^[Yy]$ ]]; then
        warn "not pushed; run 'git push' when ready"
        exit 0
    fi
fi

info "Pushing $BRANCH to origin"
git push --quiet origin "$BRANCH"
ok "pushed"

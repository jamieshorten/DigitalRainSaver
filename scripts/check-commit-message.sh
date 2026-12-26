#!/bin/sh
# Checks that a commit message's first line follows Conventional Commits
# (https://www.conventionalcommits.org): "type(optional scope): description".
#
#   scripts/check-commit-message.sh "feat(renderer): add a thing"   one subject line
#   scripts/check-commit-message.sh --range origin/main..HEAD       every commit in a range
#
# Merge and revert commits that git writes itself are let through.

types='feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert'
pattern="^($types)(\\([a-z0-9][a-z0-9._/-]*\\))?!?: [^ ].*[^.]$"

check() {
	subject=$1
	case $subject in
		"Merge "* | "Revert \""* | "fixup! "* | "squash! "*) return 0 ;;
	esac
	if ! printf '%s\n' "$subject" | grep -Eq "$pattern"; then
		echo "Not a conventional commit: $subject" >&2
		return 1
	fi
	if [ "${#subject}" -gt 72 ]; then
		echo "Subject is longer than 72 characters: $subject" >&2
		return 1
	fi
}

explain() {
	cat >&2 <<'HELP'

Commit subjects here look like:  type(optional scope): description
  types: feat fix docs style refactor perf test build ci chore revert
  e.g.   fix(renderer): keep the glow when the window is resized
The description starts after one space, doesn't end with a full stop, and the
whole line is at most 72 characters. Add "!" before the colon for a breaking change.
HELP
}

if [ "$1" = "--range" ]; then
	failed=0
	for commit in $(git rev-list --no-merges "$2"); do
		check "$(git log -1 --format=%s "$commit")" || failed=1
	done
	[ "$failed" -eq 0 ] || { explain; exit 1; }
else
	check "$1" || { explain; exit 1; }
fi

#!/bin/bash
# Merge a contributor PR in darlinghq/<repo>.
#   contrib-merge.sh <repo> <pr>               mark ready and merge the PR as is
#   contrib-merge.sh <repo> <pr> <fix-branch>  open a carry PR from darlinghq:<fix-branch> with the
#                                             original title and body, merge it, then comment on and
#                                             close the original (GitHub may already show it merged)
# Prints "<repo>#<pr> [via #<carry>] <mergeable> <state>".
set -u
repo=$1 pr=$2 fix=${3:-}
R=darlinghq/$repo

wait_mergeable() {
	local m
	for i in $(seq 18); do
		m=$(gh pr view "$1" -R $R --json mergeable --jq .mergeable)
		[ "$m" != UNKNOWN ] && break
		sleep 10
	done
	echo "$m"
}

if [ -z "$fix" ]; then
	gh pr ready "$pr" -R $R >/dev/null 2>&1
	m=$(wait_mergeable "$pr")
	[ "$m" = MERGEABLE ] && gh pr merge "$pr" -R $R --merge >/dev/null 2>&1
	sleep 3
	echo "$repo#$pr $m $(gh pr view "$pr" -R $R --json state --jq .state)"
	exit 0
fi

title=$(gh pr view "$pr" -R $R --json title --jq .title)
body=$(gh pr view "$pr" -R $R --json body --jq .body | grep -v -i -E "Generated with \[?Claude Code|^Co-Authored-By: Claude")
carry=$(gh pr list -R $R --head "$fix" --state open --json number --jq '.[0].number // empty')
if [ -z "$carry" ]; then
	url=$(gh pr create -R $R --base "$(gh repo view $R --json defaultBranchRef --jq .defaultBranchRef.name)" --head "$fix" --title "$title" \
		--body "$body

---
Carries #$pr with review fixes on top (the contributor's commits are kept)." 2>/dev/null)
	carry=${url##*/}
fi
m=$(wait_mergeable "$carry")
[ "$m" = MERGEABLE ] && gh pr merge "$carry" -R $R --merge >/dev/null 2>&1
sleep 3
state=$(gh pr view "$carry" -R $R --json state --jq .state)
if [ "$state" = MERGED ]; then
	gh pr comment "$pr" -R $R --body "Merged through #$carry, which carries your commits with review fixes on top. Thanks!" >/dev/null 2>&1
	gh pr close "$pr" -R $R >/dev/null 2>&1
fi
echo "$repo#$pr via #$carry $m $state"

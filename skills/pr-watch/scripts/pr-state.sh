#!/bin/bash
# Print the state of a pull request as JSON. Read-only.
# Usage: pr-state.sh [number|url|branch]   (default: the current branch's PR)
set -euo pipefail

url=$(gh pr view ${1:+"$1"} --json url --jq .url)
IFS=/ read -r _ _ host owner repo _ number <<<"$url"

gh api graphql --hostname "$host" -F owner="$owner" -F repo="$repo" -F number="$number" -f query='
query($owner: String!, $repo: String!, $number: Int!) {
  repository(owner: $owner, name: $repo) {
    viewerDefaultMergeMethod
    pullRequest(number: $number) {
      url title state isDraft mergeable mergeStateStatus reviewDecision headRefOid
      reviewThreads(first: 100) {
        pageInfo { hasNextPage }
        nodes { id isResolved isOutdated path line
          comments(first: 20) { nodes { author { login } body url createdAt } } }
      }
      reviews(last: 50) { nodes { author { login } state body url submittedAt } }
      comments(last: 50) { nodes { author { login } body url createdAt } }
      commits(last: 1) { nodes { commit { oid committedDate statusCheckRollup {
        state
        contexts(first: 100) {
          pageInfo { hasNextPage }
          nodes {
            __typename
            ... on CheckRun { name status conclusion detailsUrl }
            ... on StatusContext { context state targetUrl }
          }
        }
      } } } }
    }
  }
}' | jq '
def result:
  if .__typename == "StatusContext" then
    (if .state == "SUCCESS" then "pass" elif .state == "PENDING" or .state == "EXPECTED" then "pending" else "fail" end)
  elif .status != "COMPLETED" then "pending"
  elif .conclusion == "SUCCESS" or .conclusion == "NEUTRAL" then "pass"
  elif .conclusion == "SKIPPED" then "skipped"
  else "fail" end;
def note: {author: .author.login, body, url, at: (.submittedAt // .createdAt)};

.data.repository as $r | $r.pullRequest as $p
| $p.commits.nodes[0].commit as $c
| $c.statusCheckRollup as $roll
| [$roll.contexts.nodes[]? | {name: (.name // .context), result: result, url: (.detailsUrl // .targetUrl)}] as $checks
| [$p.reviewThreads.nodes[] | select(.isResolved | not)
    | {id, path, line, outdated: .isOutdated, comments: [.comments.nodes[] | note]}] as $open
| {
    url: $p.url, title: $p.title, state: $p.state, head: $p.headRefOid,
    head_committed_at: $c.committedDate,
    default_merge_method: ($r.viewerDefaultMergeMethod | ascii_downcase),
    checks: {
      total: ($checks | length),
      passed: ([$checks[] | select(.result == "pass")] | length),
      failed: [$checks[] | select(.result == "fail") | {name, url}],
      pending: [$checks[] | select(.result == "pending") | .name],
      skipped: [$checks[] | select(.result == "skipped") | .name]
    },
    open_threads: $open,
    reviews: [$p.reviews.nodes[] | select(.body != "") | note + {state}],
    comments: [$p.comments.nodes[] | note],
    blockers: [
      (if $p.state != "OPEN" then "PR is \($p.state)" else empty end),
      (if $p.isDraft then "draft" else empty end),
      (if $c.oid != $p.headRefOid then "checks are not for the head commit" else empty end),
      (if $roll == null then "no checks on the head commit"
       elif $roll.state != "SUCCESS" then "checks: \($roll.state)" else empty end),
      (if $roll.contexts.pageInfo.hasNextPage then "over 100 checks, not all read" else empty end),
      (if ($open | length) > 0 then "\($open | length) unresolved review threads" else empty end),
      (if $p.reviewThreads.pageInfo.hasNextPage then "over 100 review threads, not all read" else empty end),
      (if $p.reviewDecision == "CHANGES_REQUESTED" or $p.reviewDecision == "REVIEW_REQUIRED"
       then "review: \($p.reviewDecision)" else empty end),
      (if $p.mergeable != "MERGEABLE" then "mergeable: \($p.mergeable)" else empty end),
      (if $p.mergeStateStatus != "CLEAN" and $p.mergeStateStatus != "HAS_HOOKS"
       then "merge state: \($p.mergeStateStatus)" else empty end)
    ]
  }'

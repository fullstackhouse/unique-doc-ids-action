# What developing unique-doc-ids-action costs

CI is free: a public repo on GitHub-hosted runners. The action itself runs in its callers' jobs,
on their bill: one dependency-free bash step and, with `check-open-prs` on, a second step on
`pull_request` events that calls `gh` twice plus once per other open PR. A change that makes it
slower or adds steps costs every caller, so its PR states the added time or `gh` calls per caller
run too.

## Before you add CI work

A change that adds recurring CI cost (a job, a shard, a matrix entry, a wider trigger, a bigger
runner, a move to a paid runner net of the minutes it frees) states its estimated weekly cost in
the PR body, what the estimate rests on, and why it's worth it. Blacksmith list price: $0.002 per
vCPU-minute on Linux x64 (runner minute × vCPUs).

## Changelog

Newest first. The weekly dev-cost review adds rows and measures their effect; a PR adds none.

| Date | Change | Effect |
|---|---|---|

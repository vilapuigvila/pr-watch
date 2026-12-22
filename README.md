# pr-watch

A Claude Code plugin that watches a pull request for you. Each round it checks the PR, reports what is
new in your session, and merges once everything is green and resolved.

## Use

```
/loop 10m /pr-watch:pr-watch [PR number or URL] [extra instructions]
```

`/loop` does the repeating; `/pr-watch:pr-watch` alone does one round. Without a number or URL it uses
the current branch's PR.

To try it without merging:

```
/pr-watch:pr-watch 123 don't merge, just report
```

## What each round does

| Situation | Action |
|---|---|
| A unit, E2E or other check failed | Investigates and reports the cause, with a proposed fix |
| There are open comments | Writes each one in the session, assesses it, and proposes a fix if needed |
| Checks are still running | Says which ones and waits |
| Everything is green and resolved | Merges |
| The PR is merged or closed | Ends the loop |

Fixes are numbered, so you can answer "apply 1 and 3". It then applies them, runs the unit tests and
E2E or Maestro flows that cover the change, and commits and pushes **only if they all pass**. If
anything fails, it keeps the edits, pushes nothing and reports why. To review first, say "apply 1, don't
push".

It doesn't edit code, push, reply or resolve threads until you say so. When you tell it to reply to a review comment, it posts the reply and then
marks that thread as resolved.

## When it merges

**It merges without asking**, but only when all of these hold:

- the PR is open, not a draft, and has no conflicts;
- every check on the head commit finished and none failed (skipped checks are allowed, and named in
  the report);
- no review thread is unresolved, and no required review or requested change is pending;
- no other comment still asks for something, and no proposed fix is waiting for your answer.

It merges only the exact commit it checked, and never uses `--admin` or `--auto`. The method is what
your project's `CLAUDE.md` says, otherwise GitHub's default for you in that repo.

These rules are instructions to Claude, not an enforced lock. Use branch protection for anything that
must always hold.

## Install

```
/plugin marketplace add vilapuigvila/pr-watch
/plugin install pr-watch@pr-watch
```

## Requirements

- [`gh`](https://cli.github.com), signed in to an account that can read the PR, and merge it if you want
  merging.
- `jq` and `bash`.

## Customizing

- **Per project:** add a "PR watch" section to the project's `CLAUDE.md`.
- **Per PR:** add the instruction after the PR number.
- **For good:** edit `skills/pr-watch/SKILL.md`. `scripts/pr-state.sh` collects the PR's state and only
  reads.

## License

MIT — see [LICENSE](LICENSE).

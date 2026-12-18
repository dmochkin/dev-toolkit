---
name: manager-weekly
description: The dev-toolkit manager's weekly run - checks that the Claude subscription still covers everything the agents use (and stops all work if not), then looks up the latest releases and security patches for the stack. Use only when the user runs /manager-weekly, or from the scheduled task the user set up.
hooks:
  PreToolUse:
    - matcher: "*"
      hooks:
        - type: command
          command: bash "$CLAUDE_PROJECT_DIR/.claude/hooks/manager-guard.sh"
---

# Manager: weekly run

The weekly run writes two files, one per check:
`management/recommendations/YYYY-MM-DD-subscription-check.md` and
`management/recommendations/YYYY-MM-DD-release-check.md`. They are git-ignored, so the
weekly run needs no branch, and its subscription check never waits on a branch's state.
The daily work is the `manager-daily` skill.

## 1. Start

0. Check that the guard is active: run `uname -s`. The manager guard must refuse it. If it
   runs, the guard is not loaded (the skill was not invoked by `/manager-weekly`): do
   nothing else, and tell the user the run stopped because its guard is missing.
1. Read `.claude/manager/common.md` and follow it for the whole run: its section 1 applies
   in full, and do its section 2 now.
2. Start this run's two files (formats in section 3).

## 2. Weekly run

Two checks, in this order. The subscription check comes first, because it decides whether
the release check may use web search.

### 2.1 Subscription check

Read Anthropic's current docs and support pages on what Claude Code's plans include. Start
with the pages listed under "What the docs said" in `docs/design.md`, section "6.
Subscription check", and follow their links. Check that all of these are still covered by
the subscription, with no separate charge:

- the tools the agents use, web search included;
- desktop scheduled tasks;
- the models the agents use (Sonnet, Opus);
- usage credits staying opt-in;
- any new limit on what a plan includes beyond models, for example Claude Code only on Max.

Write the result in this run's subscription-check file, with a short quote and the URL for
each point.

If anything has moved outside the subscription, do these in this order, because once
`management/STOP.md` exists the kit refuses every tool call, this run's included:

1. Write the subscription-check file, with what changed, the quote, the URL and the date
   first, under "Stop".
2. Send the notification at once (section 4 of `common.md`).
3. Write `management/STOP.md` last: what changed, the quote, the URL and the date. The run
   ends here; the release check is skipped. `management/STOP.md` is git-ignored, so it is
   never committed.

### 2.2 Release check

For each item in `management/stack.md`, find the latest stable release and its official
release date with `bash .claude/manager/scripts/release-lookup.sh <registry> <name>`.
It answers exactly, with no web search:

- `pypi <package>`, `npm <package>`, `github <owner>/<repo>`.
- `endoflife <product>` for languages, runtimes and databases (`python`, `nodejs`,
  `postgresql`, ...); add the cycle in use (`endoflife python 3.14`) for its latest patch.
- `docker <image> [<variant>]` for a base image (`docker python slim`). Its date is when the
  tag was last pushed, not the release date: take the date from `endoflife` when the product
  is listed there.

Only when the script prints `not found:`, use the project's own release page, with web
search unless Anthropic's docs or the user say it is outside the subscription.

Security patches (UD-14): for each version in use, also look up the latest patch of its
cycle (`endoflife <product> <cycle>`, or the registry's newer patch releases). If a newer
patch fixes a published security issue (the release notes or a security advisory say so,
with its id, such as a CVE), list it under "Security patches" and under "To do" in the
release-check file: the item, the project, the version in use, the
patch, and the advisory's id and URL. The user decides whether that project takes it on its
own, as a task, before the next stack migration. Write only the "Latest release" column and
its "Released" date, plus any empty "Released" date of a version in use. Never remove rows,
and never edit any other column or text. Then set the
line `Last release check: YYYY-MM-DD` under the "Versions" heading.

Write the result in this run's release-check file: each item whose latest release changed,
and each item whose release you could not find.

### 2.3 End

Do section 3 of `.claude/manager/common.md`.

## 3. File formats

Both files follow the layout in section 5 of `.claude/manager/common.md`.

### Weekly: `YYYY-MM-DD-subscription-check.md`

```markdown
# Subscription check YYYY-MM-DD

Usage at start: 5-hour 12%, weekly 30%.

## Stop
<only when something moved outside the subscription: what changed, quote, URL>

## Questions
## To do
## Notes
<as in section 5 of common.md>

## Checked
- <point>: covered. "<short quote>" (<URL>)
```

### Weekly: `YYYY-MM-DD-release-check.md`

```markdown
# Release check YYYY-MM-DD

Usage at start: 5-hour 12%, weekly 30%.

## Questions
## To do
## Notes
<as in section 5 of common.md>

## New releases
- <item>: <version in use> → <latest release> (released YYYY-MM-DD)

## Security patches
- <item> in <project>: <version in use> → <patch>, fixes <advisory id> (<URL>)

## Not found
- <item>: <why>
```

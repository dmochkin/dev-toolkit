---
name: manager-daily
description: The dev-toolkit manager's daily run - applies the recommendations the user ticked, refreshes the project and stack lists, checks pins, collects proposals from the managed projects in ~/Developer and distributes the rules. Use only when the user runs /manager-daily, or from the scheduled task the user set up.
hooks:
  PreToolUse:
    - matcher: "*"
      hooks:
        - type: command
          command: bash "$CLAUDE_PROJECT_DIR/.claude/hooks/manager-guard.sh"
---

# Manager: daily run

The daily run keeps dev-toolkit and the managed projects in sync, and writes one file the
user ticks: `management/recommendations/YYYY-MM-DD-recommendations.md`. The weekly checks
are the `manager-weekly` skill.

## 1. Start

0. Check that the guard is active: run `uname -s`. The manager guard must refuse it. If it
   runs, the guard is not loaded (the skill was not invoked by `/manager-daily`): do nothing
   else, and tell the user the run stopped because its guard is missing.
1. Read `.claude/manager/common.md` and follow it for the whole run: its section 1 applies
   in full, and do its section 2 now.
2. Run `bash .claude/manager/scripts/start-branch.sh`. It stops on uncommitted changes
   (they are the user's work, and a run never mixes with them), updates `main` with
   `--ff-only`, and then puts dev-toolkit on this run's branch: the one `manager/*` branch
   whose pull request is not merged yet, or a new `manager/YYYY-MM-DD` from `main`. There is
   never a second open manager branch. If it prints `stop:`, tell the user its reason and
   stop.
3. Start this run's file, `management/recommendations/YYYY-MM-DD-recommendations.md`
   (format in section 3). It is the only file with items to tick.

## 2. Daily run

Do these in order.

### 2.1 Apply what the user approved

Every item and question has a stable id, given in the run that first offered it and kept
when it is carried over: `I-YYYY-MM-DD-NN` for an item, `Q-YYYY-MM-DD-NN` for a question
(the date of that first file, then a number). Run
`bash .claude/manager/scripts/carry-over.sh`. It reads only the latest
recommendations file from before today (the user ticks there; ticks in older files are
ignored), plus the weekly files written since, and checks the git history: an id counts as
committed when a commit message holds `Manager-Item: <id>` anywhere, so a squash merge of
several items still counts. It prints one line per entry:

- `apply`: ticked and not committed yet. Apply it (below).
- `waiting`: ticked and already committed on the open manager branch: it waits for the
  user's merge. Do nothing; list it under "Waiting for merge".
- `applied`: committed on `main`. Do nothing.
- `carry`: not ticked. Carry it into today's file with the same id and "(carried over from
  YYYY-MM-DD)".
- `rejected` / `dismissed`: struck through. Never offer or ask it again. Older rejections
  and dismissals come from `history.sh` (section 2.4 and section 1 of `common.md`).
- `answer`: a question ticked with an answer. Act on the answer, within the rules in
  section 1 of `common.md`. If it needs something you may not do, such as moving a
  folder or changing a project, put that under "To do" in today's file. If the answer is
  unclear, ask a follow-up question that quotes it. If acting on it means a commit, give
  the commit the question's id as its trailer (below).
- `answered`: acted on already (its id is in a commit trailer). Do nothing.
- `no-id`: a checkbox line without an id. Ask the user about it under "Questions".

A ticked question with no answer comes back as `carry`.

How to apply a ticked item:

- **New rule or decision:** add it at the end of its section in `rules/coding-style.md`, or
  at the end of `rules/user-decisions.md`, with the file's "Next free id", and raise that
  line by one. For `coding-style.md`, add a changelog line.
- **Changed rule or decision:** edit its text; it keeps its id. Add a row to the "Discarded"
  table of `management/discarded-rules.md`: id, date and time, file, old wording, new
  wording.
- **Removed rule or decision:** delete it. Its id is retired: never give it to another rule.
  Add a "Discarded" row with "deleted" as the new wording.
- Ids never move: nothing is renumbered. For `coding-style.md`, every change gets a
  changelog line.
- **New stack template:** copy the file from the project into
  `quickstart/stack-templates/<stack>/`, and list it in the "Stack templates" table of both
  `management/stack.md` and `management/stack-sample.md`.
- **Kit item:** do not apply it. Move it to "To do" in today's file, with its id.
- **Pin item:** do not apply it: you never edit project code. Move it to "To do" as
  "Pass to <project>'s agents: pin <item> to <exact version>".
- **Remove a missing project:** delete its section from `management/projects.md`.

Commit the applied items on this run's branch, one commit per item, with a message that
names the item and a trailer with its id, which is how later runs know it is applied:

```bash
git commit -m "Apply I-2026-12-01-03: <what it changes>" --trailer "Manager-Item: I-2026-12-01-03"
```

An item whose apply needs no commit (a kit or pin item moved to "To do", a project removed
from the git-ignored `management/projects.md`) is handled again by a rerun the same day,
which gives the same result, and is not carried into later files.

### 2.2 Project list

1. Run `bash .claude/manager/scripts/list-projects.sh`. It prints one line per
   project: name, status, current task, and whether `management/projects.md` lists it.
   A managed project is a folder in `~/Developer`, other than `dev-toolkit`, with
   `.agent/to-manager/status.md`; a listed project whose folder or status file is gone
   comes back as `missing`.
2. Add every `new` project to `management/projects.md`, using the section layout in
   `management/projects-sample.md`.
3. For every listed project, set Status and Current task from the script, and refresh
   Summary (one or two lines from its `README.md`).
4. For a `missing` project, set its Status to `missing` and add an item: "Remove <project>
   from the project list?". Until the user ticks it, the project stays listed and is
   skipped by collect and distribute (2.4, 2.5).

### 2.3 Pin check

Run `bash .claude/manager/scripts/pin-check.sh <project>...` with every managed
project except `missing` ones. It reads the pin files in each project folder and one folder
down (`requirements*.txt`, `pyproject.toml` with Poetry tables, `Dockerfile*` with their
`FROM` lines and `pip`, `apt-get` and `apk` installs, the compose files, `package.json`,
`pom.xml`, `build.gradle(.kts)`) and prints one line per item: project, file, item,
version, and `exact`, `not exact` or `managed` (a Maven or Gradle dependency whose version
comes from its parent or BOM, which has a line of its own). It also prints a `read` line
for every pin file it read, and a `not read` line for a pin file it cannot read (`go.mod`,
`Cargo.toml`, ...). For a `not read` file, read it yourself and judge its pins the same
way, or ask the user if you cannot.

Update `management/stack.md`, "Versions" table, from the `exact` lines:

- One row per item and exact version in use. Two versions of one item are two rows.
- Set "Version in use" and "Used by". Leave "Released" empty on a new row: the weekly
  release check fills it, so the daily run needs no web search.
- A row no project uses any more: write "no projects" in "Used by" and keep the row. The
  user decides in a stack migration whether to remove it.
- Do not touch "Latest release" or its date (the weekly release check owns them).

A `not exact` line is a range or a moving tag, so what runs can change without anyone
deciding (UD-02). Examples: `python:3.15-slim`, `ruff>=0.17`,
`ruff~=0.17`, `"react": "^18.3.1"`, `postgres:latest`. For each one, add an item:
"Pin <item> in <project> to <exact version>", using the version `management/stack.md`
already lists for other projects. If it lists none, the item asks the user which version.

### 2.4 Collect

Run `bash .claude/manager/scripts/history.sh collected`: it lists every source file
an earlier run collected (from the "Collected" section of each daily file). Then, from every
managed project except `missing` ones, read:

- the daily review files in `.agent/to-manager/daily-reviews/` that are not listed;
- the improvement items in `.agent/to-manager/retro.md` (`retro.md#<module>`) that are not
  listed.

List every file you read under "Collected" in today's file, as `<project>/<path>`, so the
next run skips it.

Never read a project's `.agent/rules/`: it is a plain copy of the master, and project agents
cannot write it (a hook refuses), so it holds nothing to collect.

For each proposal:

- **Says the same as a rule in the master** (by meaning, not wording): do not offer it. The
  master always wins.
- **Says the same as an old wording** of a changed or removed rule: run
  `bash .claude/manager/scripts/history.sh old-wordings` and compare by meaning with
  every line, whether its id is still in the master (a changed rule) or not (a removed
  one). Do not offer it. Run
  `bash .claude/manager/scripts/add-reproposal.sh <id> <project> <source date>`,
  where the source date is the date of the daily review or retro that proposed it. It adds a
  row to the "Re-proposals" table only if that exact row is not there yet (a set, not a
  counter), and prints how often the rule came back. List it under "Re-proposed discarded
  rules".
- **Already offered and struck through in an earlier file:** run
  `bash .claude/manager/scripts/history.sh rejected` and compare by meaning. Do not
  offer it.
- **Otherwise:** add it as an item, with the project and the source file. A change to a
  rule names the rule by its id.

### 2.5 Distribute

Run `bash .claude/manager/scripts/distribute.sh <project>...` with every managed
project except `missing` ones. It copies `rules/coding-style.md` and `rules/user-decisions.md`
from `main` (`git show main:rules/<file>`), never from the working tree or this run's
branch. So a rule approved today reaches projects only after the user merges its pull
request. A plain overwrite, never a merge: the master always wins, and a project has no
local additions.

It stages the files in each project's `.agent/rules-incoming/`, never in `.agent/rules/`:
the project's agents take them in with the kit's `take-rules.sh` at the start of their next
task. So rules never change under a running task, and a project that is building or paused
still gets its rules. List any `skipped:` line under "Skipped distribution".

### 2.6 End

If the line `Last release check:` in `management/stack.md` is more than 8 days old, add it
to "To do", so the user can run `/manager-weekly` by hand. Then do section 3 of
`.claude/manager/common.md`.

## 3. File format

The file follows the layout in section 5 of `.claude/manager/common.md`.


Items sit under a heading for their kind, so the user can see what each one changes. Every
item and question starts with its id (section 2.1); a new one takes today's date and the
next number in this file.

```markdown
# Recommendations YYYY-MM-DD

Usage at start: 5-hour 12%, weekly 30%.

## Questions
## To do
## Notes
<as in section 5 of common.md>

## Items

### Rule changes
- [ ] I-YYYY-MM-DD-01 · <what to change, in which file> (from <project>, <source file>)
- [ ] I-2026-12-01-04 · <...> (carried over from 2026-12-01)

### Stack templates
- [ ] I-YYYY-MM-DD-02 · <file, for which stack> (from <project>)

### Kit
- [ ] I-YYYY-MM-DD-03 · <kit change> (from <project>, <source file>)

### Pins
- [ ] I-YYYY-MM-DD-04 · Pin <item> in <project> to <exact version>

### Projects
- [ ] I-YYYY-MM-DD-05 · Remove <project> from the project list?

## Re-proposed discarded rules
- CS-07, "<old wording>", from <project>: proposed again 3 times in all (rows in the
  "Re-proposals" table).

## Skipped distribution
- <project>: no .agent folder.

## Applied this run
- I-2026-12-01-03 · <item>, commit <hash>

## Waiting for merge
- I-2026-11-30-02 · <item>: committed on manager/2026-11-30, not merged yet.

## Collected
- <project>/.agent/to-manager/daily-reviews/<file>
- <project>/.agent/to-manager/retro.md#<module>

## Model switches
- <time> <step>: Opus, because <reason>.
```


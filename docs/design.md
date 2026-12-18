# dev-toolkit design

Status: in use. Everything described here is on `main` and tested by its scripts. Not yet
proven in real use: the manager's daily jobs have not run against a real managed project.

## Purpose

dev-toolkit is the master of the shared rules, stack and agent kit for every project in
`~/Developer`. It is a public git repo and a portfolio item
(https://github.com/dmochkin/dev-toolkit); the user pushes it. So it never holds secrets,
and files that describe the user's own projects are git-ignored (see
[management/](#management)).

## Ownership

The user owns the pipeline. Every change to dev-toolkit needs the user's approval; a change
without it is not valid. The one exception is factual updates, which the manager agent makes
without approval: the factual columns of `management/stack.md`, the "Re-proposals" table in
`management/discarded-rules.md`, and adding projects to and refreshing
`management/projects.md` (see [Manager agent](#manager-agent)).

## Structure

Each top-level folder is sorted by who uses its files and how the files reach them.

```
dev-toolkit/
├── README.md
├── USER-AGENTS-STARTUP.md
├── .gitignore
├── .github/
│   └── workflows/
│       └── tests.yml
├── .claude/
│   ├── settings.json
│   ├── agents/
│   │   └── manager-opus.md
│   ├── hooks/
│   │   └── manager-guard.sh
│   └── skills/
│       └── manager/
│           ├── SKILL.md
│           └── scripts/
├── docs/
│   └── design.md
├── rules/
│   ├── coding-style.md
│   └── user-decisions.md
├── management/
│   ├── projects.md          git-ignored
│   ├── projects-sample.md
│   ├── stack.md             git-ignored
│   ├── stack-sample.md
│   ├── discarded-rules.md
│   └── recommendations/     git-ignored
├── quickstart/
│   ├── ai-agent-blueprint/
│   └── stack-templates/
│       └── python/
│           └── ruff.toml
└── tests/
    └── test-manager.sh
```

| Path | What it is | Why it is there |
| --- | --- | --- |
| `README.md` | What dev-toolkit is and how it is used. | The first file anyone opens. |
| `USER-AGENTS-STARTUP.md` | The steps the user follows to start a new project with the kit. | The entry point for a new project, next to `README.md`. It points into `quickstart/`. The user runs it; no agent does. |
| `.gitignore` | Keeps `management/recommendations/`, `management/projects.md`, `management/stack.md` and `management/STOP.md` out of git. | They describe the user's own projects, and dev-toolkit is public. |
| `.github/workflows/tests.yml` | Runs the three test suites on Linux for every pull request. | The kit must run on Linux (UD-09), and a pull request shows whether the tests pass. It uses no third-party actions. |
| `.claude/skills/manager-daily/`, `.claude/skills/manager-weekly/` | The manager agent's two skills, one per run: `/manager-daily` and `/manager-weekly`. | Claude Code finds a folder's skills under `.claude/skills/`. One skill per run keeps each one short, and the weekly run never loads the daily run's steps. |
| `.claude/manager/` | `common.md`, the rules both skills and `manager-opus` follow, and `scripts/` with the mechanical jobs. | Shared by both skills, so it lives outside `.claude/skills/`. |
| `.claude/hooks/manager-guard.sh` | The manager's guard: what it may write and run. | Both skills and `manager-opus` load it from their frontmatter, so it runs only while the manager works. |
| `.claude/agents/manager-opus.md` | The agent the manager hands a hard step to, on Opus, under the same guard. | Claude Code finds a folder's agents under `.claude/agents/`. |
| `tests/test-manager.sh` | Tests for the manager's skill text, guard and scripts. | Run after any manager change, like the kit's tests. |
| `docs/` | How dev-toolkit itself works (`design.md`), and how to maintain it by hand (`runbook.md`). | For the user and future design work, not for project agents. |
| `rules/` | What every project's agents read. | Project agents cannot read dev-toolkit, so the manager copies every file here into each project's `.agent/rules/` (see [Distribute](#2-distribute)). |
| `management/` | The manager's own bookkeeping. | Only the manager and the user use it. Nothing here goes to projects. |
| `quickstart/` | What a new project gets once, at startup. | After startup the project owns its copy. |

## Point Zero

dev-toolkit starts with no managed projects. A project counts only once the agent kit is
loaded into it. Earlier project states are ignored.

## rules/

Every rule and decision has a stable id: `CS-07` in `coding-style.md`, `UD-02` in
`user-decisions.md`. An id never changes and is never reused. A changed rule keeps its id;
a removed rule's id is retired for good; a new rule takes the next free id, which each file
states at its top. Everyone cites rules by id: reviewers, the manager, the discarded list.

### coding-style.md

The coding style handbook. Reviewers judge code against it.

### user-decisions.md

Decisions the user has accepted for all projects, each with its reasons and source. Reviewers
and agents read it so they stop re-raising settled points.

## management/

`projects.md` and `stack.md` describe the user's own projects, so they are git-ignored.
`projects-sample.md` and `stack-sample.md` are their public views: the same layout, filled
with an example project. The samples change only when the layout changes. If the real files
are lost, the manager rebuilds them on its next run from the projects themselves (see
[Pin check](#3-pin-check), [Project list](#4-project-list) and
[Release check](#5-release-check)).

### projects.md

The list of managed projects. It starts empty. One section per project:

```markdown
## hello-world

- Path: `~/Developer/hello-world`
- Summary: A minimal HTTP server that answers "Hello, world" on `/`.
- Design: [docs/design.md](../../hello-world/docs/design.md)
- Daily reviews: [daily-reviews/](../../hello-world/.agent/to-manager/daily-reviews/)
- Status: waiting for review (since 2026-12-01)
- Current task: T-02 Container Tests
```

Fields:

| Field | Holds | Source |
| --- | --- | --- |
| Path | Where the project lives in `~/Developer`. | The project folder. |
| Summary | One or two lines on what the project is. | The project's `README.md`. |
| Design | Link to the design doc. | `docs/design.md` |
| Daily reviews | Link to the daily review files. | `.agent/to-manager/daily-reviews/` |
| Status | One status from the list below, with the date it was set. | `.agent/to-manager/status.md` |
| Current task | Task id and name. | `.agent/to-manager/status.md` |

Statuses:

| Status | Meaning |
| --- | --- |
| designing | The designer is working with the user. |
| ready to build | The design is approved and waits for the user's flag. |
| building | The coder/reviewer loop is running. |
| paused | Stopped by a usage limit, waiting for the night resume. |
| waiting for user | Open questions for the user. |
| waiting for review | Code is ready for the user's review. |
| done | No work planned. |
| missing | Set by the manager: the project's folder or status file is gone. |

### stack.md

- Holds the entire current stack across all projects, so the user can see at a glance how
  far each item is behind and decide whether to upgrade.
- Not distributed. After design, a project's stack is in its own README and pin files.
- During design, the designer asks the user for versions and stack templates, and the user
  answers from this file. If nothing similar is listed, the user drafts the version.
- Makes no recommendations.
- One row per version in use. If two projects use different versions of an item, each
  version gets its own row, so the drift shows and prompts a reconciliation.
- Columns:
  1. Item
  2. Version in use (exact)
  3. Release date of the version in use (official)
  4. Latest release
  5. Release date of the latest release
  6. Used by (repos/projects)
- Upgrades happen in a planned "stack migration", when all projects move together. The one
  exception is a security patch (UD-14): a patch release that fixes a published security
  issue in a version a project uses may go into that project alone, as its own task,
  between migrations.
- Starts with the column headers only. Rows are added as projects are loaded with the kit.
- Also lists the [stack templates](#stack-templates) that exist, per stack, so the user can
  see which to copy into a new project.

### discarded-rules.md

Rules the user changed in or removed from `coding-style.md` or `user-decisions.md`, keyed by
id. It starts empty. Two tables:

**Discarded**, one row per change:

| Column | Holds |
| --- | --- |
| Id | The rule's id, such as `CS-07`. |
| Date and time | When the rule was changed or removed. |
| File | `coding-style.md` or `user-decisions.md`. |
| Old wording | The rule as it was. |
| New wording | The rule's new text, or "deleted". |

**Re-proposals**, one row per id, project and source date (the date of the daily review or
retro that proposed it). It is a set, not a counter, so a rerun, or a night when a project
is skipped, adds nothing. How often a rule came back is the number of its rows.

The master always wins. While an id is in the master, the master's text is the rule and the
"Discarded" rows are only its history; a rule that goes from A to B and back to A is simply
the master's current text, with both old wordings in the history.

Only the manager uses the file, so it stays in dev-toolkit and is not distributed:

- Projects get a plain copy of the master, so a discarded rule cannot survive in a project.
- When collecting, the manager compares daily review and retro items with the discarded
  rules by meaning, not wording, so a reworded proposal is caught too and a discarded rule
  is never offered back to the user (no load/unload cycle). Project agents don't need to
  know the list.
- Each time a project proposes a discarded rule again, the manager adds a "Re-proposals"
  row (`scripts/add-reproposal.sh`, which skips a row that is already there). Every recommendations file lists that run's re-proposed rules, with the project and
  the number of rows, for information only, not as items to tick. Repeats cost tokens, and
  a rule that keeps coming back may have been discarded wrongly.

### recommendations/

The manager's output, one file per check, named by what it holds:
`YYYY-MM-DD-recommendations.md` (daily, see [Recommendations](#1-recommendations)), and
`YYYY-MM-DD-subscription-check.md` and `YYYY-MM-DD-release-check.md` (both from the weekly
run, see [Subscription check](#6-subscription-check) and [Release check](#5-release-check)).
Only the recommendations file has items to tick.
Git-ignored: losing a few recommendation files to a machine failure does little harm.

## quickstart/

### ai-agent-blueprint/

The agent kit. The manager cannot change it: kit changes are proposals the user applies by
hand.

### stack-templates/

Starting files per stack, one folder per stack. A stack's files sit together, so `check.sh`
and the lint config it runs cannot drift apart.

- `python/ruff.toml`: the base lint and format config for Python.
- More are added from projects: when a project writes a good starting file for its stack,
  such as a `Dockerfile`, `compose.yaml`, `.dockerignore` or `check.sh`, its daily review
  offers it. Once the user approves it, it goes into `stack-templates/<stack>/` and is listed
  in `management/stack.md` and `management/stack-sample.md`.

Each project commits its own copy in its repo, because `check.sh` runs in Docker and must
see the config in a fresh clone. Projects take changes to these files in a stack migration,
not through distribution.

## Project .agent folder

What the manager reads and writes in a project sits in two folders of the project's
`.agent/`, so its reach is easy to see. `.agent/` is git-ignored in the projects, so none of
it is committed there.

```
.agent/
├── rules/              written by the manager, read by the project's agents
├── to-manager/         written by the project's agents, read by the manager
│   ├── status.md
│   ├── retro.md
│   └── daily-reviews/
├── reviewer-reports/
└── tasks.md, questions.md, worklog.md, done-checklist.md, plans/
```

Outside `.agent/`, the manager reads only the project's `README.md` and its pin files (see
[Pin check](#3-pin-check)), which must stay where their tools expect
them.

### Project status file

`.agent/to-manager/status.md` has two lines: the status and the current task. The kit's
agents write it whenever the state changes.

## Daily review point

Each project, at the end of each day it worked, writes a short file per reviewed task:
`.agent/to-manager/daily-reviews/review-[task id]-[task name]-[yyyymmdd].md`. It lists style
corrections, stack changes and kit problems.

- Task id and task name are lowercase, with spaces and dashes removed.
- Example: task "T-01 Test Agent Setup", reviewed on 2026-12-01, gives
  `review-t01-testagentsetup-20261201.md`.
- A task without a descriptive name, such as the existing T-01, leaves out the name part:
  `review-t01-20261201.md`. New tasks always get a descriptive name.

The manager collects these files into the recommendations. Nothing moves into dev-toolkit
until the user approves it.

## Manager agent

- Two skills, one per run, in `.claude/skills/manager-daily/` and
  `.claude/skills/manager-weekly/` in dev-toolkit, where Claude Code finds a folder's
  skills. Both follow `.claude/manager/common.md`, the rules every run shares. A run
  happens in a session opened in `~/Developer/dev-toolkit`, started by the user or by a
  desktop scheduled task the user set up. Each skill is an orchestrator, like the kit's
  `agent-loop` skill.

- The only agent that reads and writes outside its own project folder, and only inside
  `~/Developer`.
- Follows the same budget rule as every other agent: zero spend beyond the base subscription,
  which is already paid for. No extra usage, credits, paid APIs or paid tools. If a job
  would cost money, the manager stops and flags it in the recommendations. See
  UD-01, "Budget: zero spend", in `rules/user-decisions.md`.
- Runs on its own once a day at 05:15, or when the user starts it. The scheduled tasks the
  user sets up run the daily run at 05:15 and the weekly run once a week after it, just
  after the kit's night resume window (23:00 to 05:00, `NIGHT_RESUME_START_HOUR` and
  `NIGHT_RESUME_END_HOUR` in the kit's `config.sh`). So the manager does not take the
  usage that paused projects wait for at night. A project that resumed at night may still
  be working; both stay under the kit's usage gate.
- The run kind is the skill: `/manager-daily` (jobs 1 to 4) or `/manager-weekly` (job 6,
  then job 5). The scheduled tasks' prompts are exactly `/manager-daily` and
  `/manager-weekly`, nothing else. The manager's guard is loaded by the skill, so it runs
  only once the skill is invoked; a prompt that does not invoke a skill would run with no
  guard.
- Never changes a dev-toolkit working tree with uncommitted changes: those are the user's
  work, so the run stops and says so.
- Work only starts on the user's flag. A flag is either the user starting the work, or a
  recurring job the user set up and can stop at any time (today: the manager's daily run,
  weekly subscription and release checks). Agents never create or change
  scheduled tasks themselves.

### Runs

- A run starts only if both the 5-hour and the weekly usage window are at 70% or below,
  the reading is fresh and extra usage is off (`scripts/usage-ok.sh`). Above that, it does
  not start, so it is not cut off half way.
- The kit's usage gate applies to every session in dev-toolkit or one of its worktrees, the
  user's own sessions included: the user chose this on 2026-12-03, for now.
- The kit's usage gate applies to every session in dev-toolkit, as it does in kit projects:
  no fresh usage reading or extra usage on means every tool is refused, and 80% is a hard
  stop. dev-toolkit has no `.agent/` folder, so the gate refuses there but never pauses.
- Runs keep no state of their own. Nothing is marked "applied", "carried over" or
  "answered" in any file: every run works it out again from the files and git
  (`scripts/carry-over.sh`), so a run that stops half way, or runs twice, does no harm, and
  a missed run needs no catch-up. An item counts as applied when a commit message on `main`
  holds `Manager-Item: <id>` anywhere, so a squash merge that folds several items still
  counts.
- What earlier runs settled is read by `scripts/history.sh`, from every earlier file:
  rejected items, answered and dismissed questions, the source files already collected
  (each daily file lists them under "Collected"), and the old wordings of changed or
  removed rules. The model reads that short output, never the whole history, and nothing is
  stored that could drift from the files.
- The weekly run does not touch the branch: it writes only git-ignored files, so a dirty
  tree or a second open manager branch never stops the subscription check (UD-08).
- The mechanical jobs are scripts in `.claude/manager/scripts/`, tested by
  `tests/test-manager.sh`: the usage check, the branch, the project list, the pin check,
  carry-over, the history of earlier runs, re-proposals, distribution, the release lookup
  and the notification. The
  model keeps the judgement: collecting and wording proposals, applying approved items,
  and acting on answers.
- The manager commits to dev-toolkit on its own branch, never on `main`. The user pushes
  the branch, opens a pull request, reviews it and merges it on GitHub.
- At most one manager branch is open. `scripts/start-branch.sh` updates `main` with
  `--ff-only`, then reuses the one `manager/*` branch whose pull request is not merged, or
  makes `manager/YYYY-MM-DD` from `main`. With two open, it stops. A branch whose pull
  request was squash-merged or closed counts as open until the user deletes it locally.

### Guard

The manager is the one agent that reaches outside its own folder, so its reach is enforced
by `.claude/hooks/manager-guard.sh`, not only written in its skills. Both skills and the
`manager-opus` agent load it in their frontmatter; the kit's global guards run as well.

- A skill's hooks start when the skill is invoked and stay until the session ends. So the
  scheduled prompts invoke the skill directly (above), and each skill's first step checks
  that the guard is active: it runs `uname -s`, which only the guard refuses, and stops if
  the command runs. A session where you ran `/manager-daily` or `/manager-weekly` yourself
  stays under the guard until it ends: start a new session for other work.
- File writes: only `rules/`, `management/` and `quickstart/stack-templates/` in dev-toolkit,
  and `.agent/rules-incoming/` in a project (never `.agent/rules/`: rules reach it only
  through the project's `take-rules.sh`). Paths are resolved first
  (`..` and symlinks), so they cannot be dressed up. In `management/recommendations/`, only
  this run's files, the ones named with today's date: earlier files are the user's record.
- Bash: an allow-list. Reading commands (`ls`, `cat`, `grep`, `find` without `-exec` or
  `-delete`, `sort` and `uniq` without an output file, ...), safe git commands (status, log,
  show, diff, add, commit without `--amend`, checkout or switch to an existing branch,
  listing branches, `pull --ff-only`, a plain fetch), and the scripts in
  `.claude/manager/scripts/`. No redirects, no command substitution, no variables,
  no quoted options.
- git works on dev-toolkit only: `-C` must name it, `cd` stays inside it, and git is refused
  when the session's folder is elsewhere. Options that run a program or write a file
  (`--upload-pack`, `--exec`, `--output`, `--ext-diff`) are refused on every command.
- Other tools: reading, searching, web search, the usage tool, the task list, questions to
  the user, and the `manager-opus` agent.
  Scheduled tasks, other agents and every other tool are refused.
- When a run ends, the manager sends one notification through the kit's notifier, with the
  number of recommendation items waiting.

### Model

- Sonnet for scheduled runs.
- Opus when there are issues, when the same call or step repeats more than 3 times, or for
  unusual work. The manager logs every switch to Opus with the reason in that run's file.
- Never a model that needs usage credits (see [Subscription check](#6-subscription-check)).

### 1. Recommendations

- One file per daily run: `management/recommendations/YYYY-MM-DD-recommendations.md`, one
  checkbox per item. Items are grouped under a heading for their kind: rule changes, stack
  templates, kit, pins and projects. The weekly run writes its own files, so no run
  rebuilds another's file on the same day.
- Built from each project's [daily review point](#daily-review-point) and from the
  improvement items in each project's retrospectives (`.agent/to-manager/retro.md`), plus
  the items the [pin check](#3-pin-check) and the [project list](#4-project-list) raise.
- The user ticks what is approved. Only approved items are applied: kit items by the user,
  everything else by the manager. The manager may commit an item to dev-toolkit only after
  the user has approved it.
- Every item and question has a stable id, given when it is first offered and kept when
  it is carried over: `I-YYYY-MM-DD-NN` and `Q-YYYY-MM-DD-NN`.
- The next daily run reads only the latest earlier recommendations file, the one where the
  user ticks. It applies every ticked item, one commit each, with the item's id in a
  `Manager-Item:` commit trailer. An item is applied when its id is in a trailer on
  `main`, and waits for the user's merge while the trailer is only on the open manager
  branch, so a rerun never applies it twice. The manager never edits an earlier file.
- Unticked items carry over into the next daily file with the same id. Because only the
  latest file is read, nothing is lost and nothing is offered twice; a tick in an older
  file is ignored.
- A struck-through item is rejected: it is dropped and never offered again.
- Every file (the weekly ones too) opens with three separate sections, so the user does not
  hunt for what needs them: **Questions** (to answer), **To do** (for the user to do: kit
  items, pins to pass on, a missed check, project problems) and **Notes** (information
  only).
- A question has a checkbox and an "Answer:" line. The user writes the answer and ticks the
  box. The next daily run acts on it within the manager's limits and puts anything it may
  not do under "To do". An answered question is not carried over, so it is never asked
  again, and neither is a struck-through one. Unanswered questions carry over like unticked
  items, from the daily file and from the weekly files written since.

### 2. Distribute

- Copies every file in `rules/` from dev-toolkit's `main` branch (`git show
  main:rules/<file>`, in `scripts/distribute.sh`) into every project's `.agent/rules/`, under
  the same name. Only what the user merged reaches projects: never the working tree, and
  never a rule that waits in an open manager branch. `.agent/` is git-ignored in the
  projects, so the copies are not committed there.
- Targets: every project in `management/projects.md`. Later: an active / backlog / inactive
  pipeline, as one more field in `projects.md`.
- dev-toolkit is always the master of the rules. Distribution is a plain overwrite, never a
  merge: a project's copy is the master's file, byte for byte. Projects have no local
  additions: the kit's guards refuse project agents' writes to `.agent/rules/`, and a rule a
  project wants goes through its daily review instead.
- Rules are staged, not written in place: the manager writes them to the project's
  `.agent/rules-incoming/`, and the project's agents take them into `.agent/rules/` with
  the kit's `take-rules.sh` at the start of each task (`agent-loop`) and of design work
  (`designer`). So rules never change under a running task, and no project is skipped for
  building or being paused, which would starve a project that builds at night. Project
  agents can write neither folder; the kit's guards refuse it.

### 3. Pin check

Runs with the daily run. Reads each managed project's pinned versions and keeps the
"Version in use" and "Used by" columns of `management/stack.md` correct.

- A row no project uses any more says "no projects" in "Used by" and stays. The user decides
  in a stack migration whether to remove it.
- A version that is not pinned exactly is a range or a moving tag, for example
  `python:3.15-slim`, `ruff>=0.17`, `"react": "^18.3.1"` or `postgres:latest`: what runs can
  change without anyone deciding (UD-02). The pin check adds an item: "Pin <item> in
  <project> to <exact version>", with the version `stack.md` lists for other projects, or a
  question if it lists none. The manager never edits project code, so a ticked pin item is
  passed to the user for the project's agents.

Pin files it reads (`scripts/pin-check.sh`): `pyproject.toml` (dependency lists),
`requirements*.txt`, `Dockerfile*` (`FROM` lines), the compose files (`image:` lines) and
`package.json`. An image pinned by digest counts as exact. A new stack adds its pin files to
the script and its tests.

### 4. Project list

Runs with the daily run.

- `scripts/list-projects.sh` finds the projects and reads their status files.
- Adds a project to `management/projects.md` when it finds the kit loaded in a project
  folder in `~/Developer` that is not yet listed: one with an `.agent/to-manager/status.md`.
- Refreshes each project's Summary, Status and Current task from its `README.md` and
  `.agent/to-manager/status.md`.
- A listed project whose folder or status file is gone gets the status `missing` and an item:
  "Remove <project> from the project list?". Until the user ticks it, the project stays
  listed and is skipped by collect and distribute. A tick deletes its section.
- Makes no recommendations.

### 5. Release check

Runs weekly, after the subscription check, and only if that check passed.
`scripts/release-lookup.sh` looks items up exactly, without web search: packages on PyPI and
npm, projects with GitHub releases, languages, runtimes and databases on endoflife.date
(newest release, or the latest patch of the cycle in use), and base images on Docker Hub
(newest version tag). Only what none of these cover is looked up on its own release page,
with web search unless Anthropic's docs or the user say it is outside the subscription. For
each version in use it also looks up the latest patch of the same cycle, and flags a newer
patch that fixes a published security issue, so the user can decide to take it (UD-14). It writes only the
"Latest release" and "Release date of the latest release" columns of `management/stack.md`,
plus any empty "Release date of the version in use", and the line `Last release check:
YYYY-MM-DD`. It never removes rows and never edits any other column or text. It lists the
new releases, and any it could not find, in `YYYY-MM-DD-release-check.md`. If the last
check is more than 8 days old, the next recommendations file flags it, so the user can run
`/manager-weekly` by hand.

### 6. Subscription check

Runs weekly, before the release check. Reads Anthropic's docs and support pages on what Claude Code's plans include,
and checks that everything the agents use is still covered by the subscription: the tools
(web search included), scheduled tasks, models, and the rule that usage credits stay off.
It also watches for any new limit on what a plan includes beyond models, for example Claude
Code becoming available only on Max.

- If anything has moved outside the subscription, the manager flags it at once: a
  notification, and a "Stop" section at the top of `YYYY-MM-DD-subscription-check.md`,
  which also lists each point checked, with a quote and URL.
- All agent work is then blocked and stays stopped until the user has resolved it. The
  manager writes the subscription-check file, sends the notification, and writes
  `management/STOP.md` with the reason last, because the kit's hooks refuse every tool call
  while it exists, the manager's own included. Only the user deletes it. It is git-ignored.

> **Models that need usage credits never run.** Desktop can skip a scheduled task whose model
> requires usage credits on the plan, "including Run now"
> (https://code.claude.com/docs/en/desktop-scheduled-tasks). With usage credits off, such a
> model cannot be used at all, so no agent, scheduled or not, may depend on one.

What the docs said on 2026-12-02:

- Claude Code activity on a plan counts against the plan's limits: "all activity in both
  tools counts against the same limits"
  (https://support.claude.com/en/articles/11145838-using-claude-code-with-your-pro-or-max-plan).
- No page says whether web search in Claude Code has a separate charge on a plan. The API's
  web search has a per-search price, which applies to API keys, not to plans
  (https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool).
- Usage credits are opt-in. Once on, requests beyond the plan's limits switch to
  pay-as-you-go at API rates. With them off, there is only the plan's included usage
  (https://support.claude.com/en/articles/12429409-).
- Desktop scheduled tasks state no separate charge
  (https://code.claude.com/docs/en/desktop-scheduled-tasks).

## Dropped

- A base done-checklist. The kit template already ships `.agent/done-checklist.md` with the
  general items, so a second copy would duplicate it.

## Kit changes from this design (applied)

These kit changes came from this design. All of them are in the kit and covered by its tests
(`tests/test-hooks.sh`, `tests/test-template.sh`); they stay listed so their reasons are kept.

- The kit's agents read the distributed rules in `.agent/rules/` (`coding-style.md` and
  `user-decisions.md`), the base for their work, so they don't spend tokens arguing over
  settled points. This includes the reviewer: it may read `.agent/rules/` and nothing else
  in `.agent/`. The rules are not design or intent, so it still judges the code alone.
- Kit `CLAUDE.md`, "The user decides", has the flag rule from
  [Manager agent](#manager-agent).
- Reviewer reports are in `.agent/reviewer-reports/`, and the retrospective is in
  `.agent/to-manager/retro.md` (kit `CLAUDE.md`, the `agent-loop` skill and
  `setup-project.sh`).
- During design, the `designer` skill asks the user for versions and stack templates (see
  [stack.md](#stackmd)).
- The kit's `usage-gate.sh` refuses every tool call, in every session, while
  `~/Developer/dev-toolkit/management/STOP.md` exists (see
  [Subscription check](#6-subscription-check)).
- The kit's agents write `.agent/to-manager/status.md` and the daily reviews in
  `.agent/to-manager/daily-reviews/` (see [Project status file](#project-status-file)).
- The kit's `bash-guard.sh` refuses commits, merges, rebases, cherry-picks, reverts, `am`,
  resets and a `git pull` that is not `--ff-only` while a project is on `main`, or when the
  command itself switches to `main`. It refuses moving `main` from another branch
  (`branch -f`, `update-ref`, a fetch into `main`) anywhere. `main` changes only through a
  pull request the user merges on GitHub.
- The build loop runs the project's `scripts/check-branch-protection.sh` before any task
  (UD-10). Through read-only `gh api` calls, it checks that `main` takes changes only
  through pull requests, requires the `checks` CI job, blocks force pushes and cannot be
  deleted, from classic branch protection or a ruleset. Only protection that binds the
  user counts, since agents use the user's credentials: classic protection with "Do not
  allow bypassing the above settings" (`enforce_admins`), or a ruleset GitHub reports the
  user can never bypass (`current_user_can_bypass` is `never`). Private repositories need
  a paid GitHub plan for this; the user has GitHub Pro. With no remote, `gh` missing or not logged in, or protection off,
  it stops the loop and says what is missing. `setup-project.sh` runs it with `--setup`,
  where no remote yet is fine. The agent runs only the script, so the guard needs no change.
- The guards are a safety net, not a guarantee: a command can always be spelled in a way no
  pattern foresees. The guarantees are elsewhere:
  - `setup-project.sh` sets a push URL that cannot work (`remote.origin.pushurl no_push`),
    so a push fails however it is spelled. The user pushes by naming the real URL.
  - The project's `.github/workflows/checks.yml` reruns the secret scan and
    `scripts/check.sh` on every pull request, so skipping the local hook gains nothing.
  - `file-guard.sh` compares real paths (links followed, `..` gone), so
    `~/.claude/../.claude/agent-kit` is still the kit.
- In a kit project, a change to `scripts/check.sh`, `scripts/scan-secrets.sh`,
  `scripts/requirement-tests.sh`, `scripts/check-branch-protection.sh`,
  `scripts/review-diff.sh` or `.github/workflows/` needs the user's yes, from both guards,
  because a weaker check is the one way left to get bad code past CI. `review-diff.sh` is
  one of them because it decides what the reviewer sees. Applying a patch (`patch`,
  `git apply`) asks too, since a patch can change any file.
- The kit's own files in a project (`.claude/hooks/`, `agents/`, `skills/`, `commands/`,
  `.mcp.json`, `CLAUDE.md`) are refused to agents, also through `git restore` or
  `git checkout <commit> -- <file>`.
- The usage gate resolves a path before it lets a file in `.agent/` through while paused or
  over the hard stop, so `.agent/../src/app.py` is not taken for one.
- The approval of a project's task list and done checklist is `.agent/approved.md`, which
  only the user writes, with `~/.claude/agent-kit/approve.sh`. Both guards refuse agents
  the file and the script, so an agent cannot approve its own plan; the build loop starts
  only when the file holds both approvals.
- The reviewer guard resolves every Read, Grep and Glob path (`..`, double slashes,
  symlinks) and refuses one outside the project; a Glob pattern or Grep file filter may not
  hold `..` or an absolute path.
- `bash-guard.sh` also refuses: `git` and `gh` called by a path, git options with separate
  values (`--work-tree . push`), aliases, remote and push URL changes, `gh repo`
  create/fork/edit/delete, `gh gist`, `gh release` changes, writing `gh api` calls, any
  `core.hooksPath` or `GIT_CONFIG_*` setting, any `.githooks` path, `.env` files with any
  suffix (but `.example`, `.sample`, `.template`) and globs that match them, recursive greps
  of the project root or home (`git grep` reads only tracked files and is fine), `rg` with
  its ignore rules off (`-u`, `--no-ignore`, `--hidden`), reading the environment
  (`printenv`, a bare `env`), and any
  writer in a command that names `~/.claude`, the kit or a settings file. It asks before a
  download is run in the same command, and refuses one run straight in a shell. It asks
  before `docker pull`, which CS-20 counts as an install.
- It allows a commit message that contains `-n`, a search for a key's name
  (`grep -rn OPENAI_API_KEY src/`; only setting or reading a key's value is refused), and the
  word `profiles` (only the macOS `profiles` command with a subcommand or flag is refused).
  System commands count only where a command starts, so `grep -n passwd src/auth.py` is
  fine.
- The kit runs on macOS and Linux (UD-09): notifications use `osascript` on macOS and
  `notify-send` on Linux when it is there, and the hooks refuse Linux system commands
  (`systemctl`, `crontab`, firewalls) and ask before `apt`, `dnf`, `snap` and other
  installs. Windows is a future improvement.
- dev-toolkit's `.github/workflows/tests.yml` runs the three test suites on Linux for every
  pull request.

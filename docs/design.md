# dev-toolkit design

Status: design. The manager agent, the daily review point and the project status file
described below do not exist yet. Each section says what exists today.

## Purpose

dev-toolkit is the master of the shared rules, stack and agent kit for every project in
`~/Developer`. It is a private git repo; the user pushes it. It will likely go public later,
as a portfolio item, so it never holds secrets.

## Ownership

The user owns the pipeline. Every change to dev-toolkit needs the user's approval; a change
without it is not valid. The one exception is factual updates, which the manager agent makes
without approval: the factual columns of `rules/stack.md`, and adding projects to and
refreshing `management/projects.md` (see [Manager agent](#manager-agent)).

## Structure

Each top-level folder is sorted by who uses its files and how the files reach them.

```
dev-toolkit/
├── README.md
├── USER-AGENTS-STARTUP.md
├── .gitignore
├── docs/
│   └── design.md
├── rules/
│   ├── coding-style.md
│   ├── user-decisions.md
│   ├── discarded-rules.md
│   └── stack.md
├── management/
│   ├── projects.md
│   └── recommendations/
└── quickstart/
    ├── ai-agent-blueprint/
    └── stack-templates/
        └── python/
            └── ruff.toml
```

| Path | What it is | Why it is there |
| --- | --- | --- |
| `README.md` | What dev-toolkit is and how it is used. | The first file anyone opens. |
| `USER-AGENTS-STARTUP.md` | The steps the user follows to start a new project with the kit. | The entry point for a new project, next to `README.md`. It points into `quickstart/`. The user runs it; no agent does. |
| `.gitignore` | Keeps `management/recommendations/` out of git. | |
| `docs/` | How dev-toolkit itself works. | For the user and future design work, not for project agents. |
| `rules/` | What every project's agents read. | Project agents cannot read dev-toolkit, so the manager copies every file here into each project's `.agent/` (see [Distribute](#2-distribute)). |
| `management/` | The manager's own bookkeeping. | Only the manager and the user use it. Nothing here goes to projects. The manager's own files go here once it is designed. |
| `quickstart/` | What a new project gets once, at startup. | After startup the project owns its copy. |

## Point Zero

dev-toolkit starts with no managed projects. A project counts only once the agent kit is
loaded into it. Earlier project states are ignored.

## rules/

### coding-style.md

The coding style handbook. Added once the user's review of the draft is done.

### user-decisions.md

Decisions the user has accepted for all projects, each with its reasons and source. Reviewers
and agents read it so they stop re-raising settled points.

### discarded-rules.md

Rules the user removed from or replaced in `coding-style.md` or `user-decisions.md`. When a
rule changes, its old wording goes on this list. It starts empty.

It is a table with one row per change:

| Column | Holds |
| --- | --- |
| Date and time | When the rule was removed or replaced. |
| File | `coding-style.md` or `user-decisions.md`. |
| Old wording | The rule as it was. |
| New wording | The rule that replaced it, or "deleted". |

It lives next to the rules it tracks, and is distributed with them:

- The manager uses it to stop a removed rule from being collected back into the master from
  a project copy (no load/unload cycle). See [Distribute](#2-distribute).
- Project agents use it to see that a rule was removed on purpose, so they don't propose it
  again as a local addition.

### stack.md

- Holds the entire current stack across all projects, so the user can see at a glance how
  far each item is behind and decide whether to upgrade.
- The designer takes versions from it when pinning. If nothing similar is listed, the user
  drafts the version during the design stage.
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
- Upgrades happen on planned "stack migration days", when all projects move together.
- Starts with the column headers only. Rows are added as projects are loaded with the kit.
- Also lists the [stack templates](#stack-templates) that exist, per stack, so the designer
  in a project can see them and tell the user which to copy.

## management/

### projects.md

The list of managed projects. It starts empty. One section per project:

```markdown
## hello-world

- Path: `~/Developer/hello-world`
- Summary: A minimal HTTP server that answers "Hello, world" on `/`.
- Design: [docs/design.md](../../hello-world/docs/design.md)
- Reviews: [.agent/reviews/](../../hello-world/.agent/reviews/)
- Status: waiting for review (since 2026-12-01)
- Current task: T-02 Container Tests
```

Fields:

| Field | Holds | Source |
| --- | --- | --- |
| Path | Where the project lives in `~/Developer`. | The project folder. |
| Summary | One or two lines on what the project is. | The project's `README.md`. |
| Design | Link to the design doc. | `docs/design.md` |
| Reviews | Link to the review files. | `.agent/reviews/` |
| Status | One status from the list below, with the date it was set. | `.agent/status.md` |
| Current task | Task id and name. | `.agent/status.md` |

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

### recommendations/

The manager's output, one file per run (see [Recommendations](#1-recommendations)).
Git-ignored: losing a few recommendation files to a machine failure does little harm.

## quickstart/

### ai-agent-blueprint/

The agent kit. The user moves it here from `~/Developer/ai-agent-test/`. The manager cannot
change it: kit changes are proposals the user applies by hand.

### stack-templates/

Starting files per stack, one folder per stack. A stack's files sit together, so `check.sh`
and the lint config it runs cannot drift apart.

- `python/ruff.toml`: the base lint and format config for Python.
- More are added from projects: when a project writes a good starting file for its stack,
  such as a `Dockerfile`, `compose.yaml`, `.dockerignore` or `check.sh`, its daily review
  offers it. Once the user approves it, it goes into `stack-templates/<stack>/` and is listed
  in `rules/stack.md`.

Each project commits its own copy in its repo, because `check.sh` runs in Docker and must
see the config in a fresh clone. Projects take changes to these files on stack migration
days, not through distribution.

## Project status file

Each managed project keeps `.agent/status.md` with two lines: the status and the current
task. The kit's agents write it whenever the state changes. `.agent/` is git-ignored in the
projects, so the file stays private.

## Daily review point

Each project, at the end of each day it worked, writes a short file per reviewed task:
`.agent/reviews/daily-reviews/review-[task id]-[task name]-[yyyymmdd].md`. It lists style corrections,
stack changes and kit problems.

- Task id and task name are lowercase, with spaces and dashes removed.
- Example: task "T-01 Test Agent Setup", reviewed on 2026-12-01, gives
  `review-t01-testagentsetup-20261201.md`.
- A task without a descriptive name, such as the existing T-01, leaves out the name part:
  `review-t01-20261201.md`. New tasks always get a descriptive name.

The manager collects these files into the recommendations. Nothing moves into dev-toolkit
until the user approves it.

## Manager agent

Not built yet.

- The only agent that reads and writes outside its own project folder, and only inside
  `~/Developer`.
- Follows the same budget rule as every other agent: zero spend beyond the base subscription,
  which is already paid for. No extra usage, credits, paid APIs or paid tools. If a job
  would cost money, the manager stops and flags it in the recommendations. See
  "Budget: zero spend" in `rules/user-decisions.md`.
- Runs on its own once a day, between 11pm and 5am, or when the user starts it.
- Work only starts on the user's flag. A flag is either the user starting the work, or a
  recurring job the user set up and can stop at any time (today: the manager's daily run
  and monthly market check). Agents never create or change scheduled tasks themselves.

### 1. Recommendations

- One file per run: `management/recommendations/YYYY-MM-DD.md`, one checkbox per item.
- Built from each project's [daily review point](#daily-review-point).
- The user ticks what is approved. Only approved items are applied: kit items by the user,
  everything else by the manager. The manager may commit an item to dev-toolkit only after
  the user has approved it.

### 2. Distribute

- Copies every file in `rules/` into every project's `.agent/`, under the same name.
  `.agent/` is git-ignored in the projects, so the copies are not committed there.
- Targets: every project in `management/projects.md`. Later: an active / backlog / inactive
  pipeline, as one more field in `projects.md`.
- dev-toolkit is always the master of the rules. Collect and distribute happen at different
  times, so distribution of `coding-style.md` and `user-decisions.md` works like a git merge:
  - A rule in the master and not in the project copy is added to the copy.
  - A rule in `discarded-rules.md` is removed from the project copy.
  - A rule only in the project copy, and not discarded, is a local addition not yet
    collected. It is kept, and offered in the next recommendations.
- `discarded-rules.md` and `stack.md` are copied over the project copy as they are.

### 3. Internal stack check

Runs with the daily run. Reads each managed project's pinned versions and keeps the
"Version in use" and "Used by" columns of `rules/stack.md` correct. Makes no recommendations.

### 4. Project list

Runs with the daily run.

- Adds a project to `management/projects.md` when it finds the kit loaded in a project
  folder in `~/Developer` that is not yet listed: one with an `.agent/status.md`.
- Refreshes each project's Summary, Status and Current task from its `README.md` and
  `.agent/status.md`.
- Makes no recommendations.

### 5. Market check

Runs monthly, on the 1st. Searches the internet for new versions and writes only the
"Latest release" and "Release date of the latest release" columns of `rules/stack.md`. It
never removes rows and never edits any other column or text. If a month's check was missed,
the next recommendations file flags it, so the user can run it by hand.

## Dropped

- A base done-checklist. The kit template already ships `.agent/done-checklist.md` with the
  general items, so a second copy would duplicate it.

## Open

- Kit change: the kit's agents read the distributed rules in `.agent/` (`coding-style.md`,
  `user-decisions.md`, `discarded-rules.md`, `stack.md`), the base for their work, so they
  don't spend tokens arguing over settled points. The user edits the kit.
- Kit change: replace "Work starts only when the user says so. Nothing is fully automated."
  (kit `CLAUDE.md`, "The user decides") with the flag rule in
  [Manager agent](#manager-agent). The user edits the kit.
- Kit change: the reviewer reports move from `.agent/reviews/` to
  `.agent/reviews/reviewer-reports/` (kit `CLAUDE.md` and the `agent-loop` skill), next to
  `.agent/reviews/daily-reviews/`. The user edits the kit.
- Kit change: project agents never edit `.agent/stack.md`; they propose stack changes in
  their daily review. A rule in the kit's `CLAUDE.md`, and the kit's `file-guard.sh` hook
  blocks writes to the file. The user edits the kit.
- Before dev-toolkit goes public: decide whether `management/projects.md` stays in git.
- Kit change: the kit's agents write `.agent/status.md` (see
  [Project status file](#project-status-file)). The user edits the kit.

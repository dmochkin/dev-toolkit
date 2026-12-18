# dev-toolkit

Start every project from one template, let Claude Code agents develop it under
guardrails, and keep all your projects' rules and versions in sync, with you approving
every change.

## Why

Once you have AI agents building more than one project, each project starts to drift:

- **Rules drift.** Every project picks its own conventions, and agents ask you the same
  settled questions again and again, project after project.
- **Versions drift.** One project pins Python 3.14, another floats on `python:latest`, and
  nobody decided it.
- **Agents go too far.** Without guardrails an agent can push to `main`, read a `.env`,
  change its own settings or "fix" the hook that stopped it.
- **Spend goes up.** A long agent run can burn the plan's limits overnight or tip into paid
  extra usage.
- **You can't watch it all.** Ideas from one project's reviews never reach the others.

dev-toolkit is one place for these decisions. It holds a single master copy of the rules
and versions, a kit that **enforces** them in every project (hooks, not just prompts), and
a manager agent that keeps everything in sync. Agents only **propose**: nothing changes
until you approve it.

## Is this for you?

It fits if you:

- build several projects with **Claude Code in the Claude desktop app**, mostly on your own;
- want agents to do long, multi-step work (design → code → review) while you review and
  merge;
- want hard limits: no pushes, no secrets, no spend beyond the subscription;
- work on macOS or Linux.

It's not a fit if you use other coding agents (Cursor, Copilot, ...), work on Windows, or
work on a team that already has its own review and governance process. It's opinionated
and built for one person's setup. Fork it and change the rules to make them yours.

## What it does

dev-toolkit has three parts:

1. **Rules** (`rules/`): the coding style and the decisions that are settled for every
   project. Each rule has a stable id (`CS-07`, `UD-02`), so agents cite rules instead of
   arguing about them.
2. **Agent kit** (`quickstart/ai-agent-blueprint/`): global guards installed once into
   Claude Code, and a project template with a designer, a coder and a reviewer agent that
   work in a loop. Hooks stop the agents from pushing, reading secrets, changing their own
   rules or going over 80% of the plan's usage.
3. **Manager** (`/manager-daily`, `/manager-weekly`): a guarded agent that runs in
   dev-toolkit. Every day it collects what the projects learned, checks their version pins,
   copies the latest rules into each project and writes you one file of recommendations to
   tick. Every week it checks that the subscription still covers everything, and looks up
   new releases and security patches.

```mermaid
flowchart LR
    you(["You"])
    subgraph toolkit["dev-toolkit"]
        rules["rules/<br/>coding style, decisions"]
        stack["management/stack.md<br/>exact versions"]
        kit["agent kit<br/>guards + agents"]
        manager["manager<br/>daily / weekly"]
    end
    subgraph projects["~/Developer"]
        p1["project A<br/>designer · coder · reviewer"]
        p2["project B<br/>designer · coder · reviewer"]
    end
    kit -- "set up once" --> p1 & p2
    manager -- "latest rules" --> p1 & p2
    p1 & p2 -- "reviews, retros, pins" --> manager
    manager -- "recommendations to tick" --> you
    you -- "approve, merge" --> rules & stack
```

## A day with dev-toolkit

Here's an example with two projects, `notes-app` and `todo-api`.

1. **Evening.** In `todo-api`, you start the build loop (`agent-loop`). The coder builds task
   T-03 on its own branch and the reviewer checks it against `rules/coding-style.md`. You
   get a branch to review and merge. When the coder tries `git push`, a hook refuses.
2. **Night.** Usage reaches 78%. The loop writes a plan, pauses, and resumes by itself after
   the limit resets.
3. **05:15.** `/manager-daily` runs. It notices that `notes-app` floats on
   `python:3.15-slim`, and that `todo-api`'s reviewer proposed a new rule. It copies the
   current rules into both projects and writes you one file.
4. **Morning.** You open the file, tick what you agree with and answer the questions:

   ```markdown
   # Recommendations 2026-12-18

   Usage at start: 5-hour 4%, weekly 21%.

   ## Questions
   - [ ] Q-2026-12-18-01 · todo-api has a go.mod the pin check
     cannot read. Are its versions exact? (from pin check)
     Answer:

   ## Items

   ### Rule changes
   - [x] I-2026-12-18-01 · Add to coding-style.md: "Log the request
     id in every error message" (from todo-api, daily review)

   ### Pins
   - [ ] I-2026-12-18-02 · Pin python in notes-app to 3.15.1-slim
   ```

5. **Next run.** The manager applies what you ticked on its own branch, one commit per item.
   You review and merge it. From then on, every project's agents follow the new rule.

## How to use it

### What it needs

- macOS or Linux, `git`, `jq` and `bash`.
- The Claude desktop app, for its usage tool (`mcp__ccd_session_mgmt__get_usage`). The kit's
  usage gate refuses work without a fresh reading from it, so outside the desktop app every
  gated session stops. `quickstart/ai-agent-blueprint/tests/fixtures/` holds a real answer
  of the tool, so a change in its shape fails the tests.
- The GitHub CLI (`gh`), logged in, for the branch protection check (UD-10). Private
  repositories need a paid GitHub plan for branch protection.
- Docker, for the projects' checks (UD-04).

### Get started

1. **Install the kit's guards once:** `bash quickstart/ai-agent-blueprint/global/install.sh`.
2. **Start a project:** follow [USER-AGENTS-STARTUP.md](USER-AGENTS-STARTUP.md). It covers
   setup, design with the `designer` skill, and the build loop.
3. **Run the manager:** open a session in dev-toolkit and type `/manager-daily` or
   `/manager-weekly`, or set them up as desktop scheduled tasks
   ([runbook](docs/runbook.md#run-the-manager)).

### Ground rules

- **Rules:** every file in `rules/` is what project agents work from. Each project keeps a
  copy in its git-ignored `.agent/rules/` folder.
- **Versions:** take them from `management/stack.md`. Upgrades happen in a planned stack
  migration, when all projects move together. A security patch may go into one project on
  its own, between migrations (UD-14).
- **Stack templates:** a project commits its own copy, because its checks run in Docker and
  must see the files in a fresh clone. It takes changes in a stack migration.
- **Changes:** the user approves every change before it enters dev-toolkit. A change without
  that approval is not valid.

### Where things are

- `USER-AGENTS-STARTUP.md`: start a new project with the agent kit, step by step.
- `rules/coding-style.md`: write and review code. Reviewers judge code against it, not
  their own taste.
- `rules/user-decisions.md`: what is already settled for all projects.
- `management/projects.md`: which projects are managed and where each one stands.
  Git-ignored; `projects-sample.md` shows its layout.
- `management/stack.md`: the exact version of every tool, package and base image.
  Git-ignored; `stack-sample.md` shows its layout.
- `management/discarded-rules.md`: which rules were removed or replaced, and when.
- `quickstart/ai-agent-blueprint/`: the agent kit.
- `quickstart/stack-templates/`: starting files per stack, such as `python/ruff.toml`.
- `.claude/skills/manager-daily/`, `.claude/skills/manager-weekly/`: the manager's two
  runs. `.claude/manager/` holds the rules both follow and their scripts.
- `tests/`, `quickstart/ai-agent-blueprint/tests/`: the three test suites. They use
  throwaway folders, never your real `~/.claude`.
- [docs/runbook.md](docs/runbook.md): maintaining dev-toolkit by hand (rules, projects,
  stack migrations, tests).
- [docs/design.md](docs/design.md): how it all works, in full.

This is a public repo: it never holds secrets, and the files that describe your own
projects are git-ignored.

# dev-toolkit

The master of the shared rules, stack and agent kit for every project in `~/Developer`.
A public repo: it never holds secrets, and the files that describe the user's own projects
are git-ignored.

## What is in it

| Path | Use it to |
| --- | --- |
| `USER-AGENTS-STARTUP.md` | Start a new project with the agent kit, step by step, by hand. |
| `rules/coding-style.md` | Write and review code. Reviewers judge code against it, not their own taste. |
| `rules/user-decisions.md` | Check what is already settled for all projects before raising it again. |
| `management/projects.md` | See which projects are managed and where each one stands. Git-ignored; `projects-sample.md` shows its layout. |
| `management/stack.md` | Pick the exact version of every tool, package and base image. Git-ignored; `stack-sample.md` shows its layout. |
| `management/discarded-rules.md` | See which rules were removed or replaced, and when. |
| `quickstart/ai-agent-blueprint/` | The agent kit: designer, coder and reviewer agents. |
| `quickstart/ai-agent-blueprint/tests/` and `tests/` | The three test suites (kit hooks, project template, manager), run after any change; see the runbook. They use throwaway folders, never your real `~/.claude`. |
| `quickstart/stack-templates/` | Starting files per stack, such as `python/ruff.toml`. |
| `.claude/skills/manager/` | Run the manager agent: `/manager daily` or `/manager weekly`. |
| `docs/design.md` | How dev-toolkit works, including the manager agent. |

## What it needs

- macOS or Linux, `git`, `jq` and `bash`.
- The Claude desktop app, for its usage tool (`mcp__ccd_session_mgmt__get_usage`). The kit's
  usage gate refuses work without a fresh reading from it, so outside the desktop app every
  gated session stops. `quickstart/ai-agent-blueprint/tests/fixtures/` holds a real answer
  of the tool, so a change in its shape fails the tests.
- The GitHub CLI (`gh`), logged in, for the branch protection check (UD-10). Private
  repositories need a paid GitHub plan for branch protection.
- Docker, for the projects' checks (UD-04).

## How it is used

- **New project:** follow `USER-AGENTS-STARTUP.md`.
- **Rules:** every file in `rules/` is what project agents work from. Each project keeps a
  copy in its git-ignored `.agent/rules/` folder.
- **Versions:** take them from `management/stack.md`. Upgrades happen in a planned stack
  migration, when all projects move together. A security patch may go into one project on
  its own, between migrations (UD-14).
- **Stack templates:** a project commits its own copy, because its checks run in Docker and
  must see the files in a fresh clone. It takes changes in a stack migration.
- **Changes:** the user approves every change before it enters dev-toolkit. A change without
  that approval is not valid.

The manager agent keeps the projects and dev-toolkit in sync (see `docs/design.md`). The
runbook below is the same work done by hand.

## Runbook

Every change to dev-toolkit goes on a branch made from `main`. The user reviews the branch
locally, then pushes it, opens a pull request and merges it on GitHub once the checks pass
(UD-11). Nobody pushes to `main`
directly. The "Tests" workflow runs the three test suites on Linux for every pull request;
run them locally too:

```bash
bash quickstart/ai-agent-blueprint/tests/test-hooks.sh
```

```bash
bash quickstart/ai-agent-blueprint/tests/test-template.sh
```

```bash
bash tests/test-manager.sh
```

The kit runs on macOS and Linux. Windows is a future improvement.

### Start a new project

Follow `USER-AGENTS-STARTUP.md`.

Every rule has a stable id (`CS-07`, `UD-02`). Ids never change and are never reused.

### Change or remove a rule

1. Edit the rule in `rules/coding-style.md` or `rules/user-decisions.md`. A changed rule
   keeps its id. A removed rule's id is retired: no other rule ever gets it.
2. Add a row to the "Discarded" table of `management/discarded-rules.md`: id, date and time,
   file, old wording, and the new wording or "deleted".
3. For `coding-style.md`, add a line to its changelog.

### Add a rule

Add it at the end of its section in `rules/coding-style.md` (with a changelog line) or at the
end of `rules/user-decisions.md` (with its reason and source). Give it the file's "Next free
id" and raise that line by one.

### Copy the rules into a project

`setup-project.sh` copies them from `main` when it creates a project. After that the
manager stages new copies in each project's `.agent/rules-incoming/`, and the project's
agents take them in at their next task. By hand: copy every file in `rules/` (from `main`)
into the project's `.agent/rules-incoming/`. A plain overwrite: the master always wins, and
projects keep no local additions.

### Add a project

Add a section to `management/projects.md`, using the fields in
[docs/design.md](docs/design.md#projectsmd).

### Stack migration

1. Pick the new versions from the "Latest release" column of `management/stack.md`.
2. Update the pins in every managed project and in `quickstart/stack-templates/`.
3. Update the "Version in use" and release date columns of `management/stack.md`.
4. Decide whether to remove the rows whose "Used by" says "no projects".

# Runbook

How to maintain dev-toolkit by hand: the same work the manager does, plus the steps only
the user takes. For what dev-toolkit is, see the [README](../README.md).

Every change to dev-toolkit goes on a branch made from `main`. The user reviews the branch
locally, then pushes it, opens a pull request and merges it on GitHub once the checks pass
(UD-11). Nobody pushes to `main` directly. The "Tests" workflow runs the three test suites
on Linux for every pull request; run them locally too:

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

## Run the manager

Open a session in `~/Developer/dev-toolkit` and type `/manager-daily` or `/manager-weekly`.
To run them on their own, set up two desktop scheduled tasks whose prompts are exactly
`/manager-daily` (every day at 05:15) and `/manager-weekly` (once a week, after it). The
prompt must invoke the skill itself: that is what loads the manager's guard. The daily
run's file is `management/recommendations/YYYY-MM-DD-recommendations.md`: tick what you
approve there, and the next daily run applies it.

## Start a new project

Follow [USER-AGENTS-STARTUP.md](../USER-AGENTS-STARTUP.md).

Every rule has a stable id (`CS-07`, `UD-02`). Ids never change and are never reused.

## Change or remove a rule

1. Edit the rule in `rules/coding-style.md` or `rules/user-decisions.md`. A changed rule
   keeps its id. A removed rule's id is retired: no other rule ever gets it.
2. Add a row to the "Discarded" table of `management/discarded-rules.md`: id, date and time,
   file, old wording, and the new wording or "deleted".
3. For `coding-style.md`, add a line to its changelog.

## Add a rule

Add it at the end of its section in `rules/coding-style.md` (with a changelog line) or at the
end of `rules/user-decisions.md` (with its reason and source). Give it the file's "Next free
id" and raise that line by one.

## Copy the rules into a project

`setup-project.sh` copies them from `main` when it creates a project. After that the
manager stages new copies in each project's `.agent/rules-incoming/`, and the project's
agents take them in at their next task. By hand: copy every file in `rules/` (from `main`)
into the project's `.agent/rules-incoming/`. A plain overwrite: the master always wins, and
projects keep no local additions.

## Add a project

Add a section to `management/projects.md`, using the fields in
[docs/design.md](design.md#projectsmd).

## Stack migration

1. Pick the new versions from the "Latest release" column of `management/stack.md`.
2. Update the pins in every managed project and in `quickstart/stack-templates/`.
3. Update the "Version in use" and release date columns of `management/stack.md`.
4. Decide whether to remove the rows whose "Used by" says "no projects".

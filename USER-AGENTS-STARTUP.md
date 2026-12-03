# Startup

How to start a new project in `~/Developer` with the agent kit. Run every command from the
dev-toolkit folder. `<project>` is the new project's folder name.

## Once per machine: install the kit's global part

Adds the kit's guards (hooks and deny rules) to `~/.claude/settings.json`. The user runs this,
because agents never change Claude settings. It needs `jq`. The kit runs on macOS and Linux;
Windows is not supported yet (a future improvement).

```bash
bash quickstart/ai-agent-blueprint/global/install.sh
```

The script backs up `~/.claude/settings.json` first and merges into it. It prints the command
to undo the run. Start a new session afterwards, so the guards take effect.

## For each new project

### 1. Create the project

```bash
bash quickstart/ai-agent-blueprint/project-template/setup-project.sh <project>
```

A bare name makes `~/Developer/<project>`; a path with a `/` uses that folder, new or
existing. The script copies the kit's project files, never overwriting a file that already
exists, and adds the kit's lines to `.gitignore`, including `.agent/`. It copies
dev-toolkit's rules (`coding-style.md` and `user-decisions.md`) into `.agent/rules/` from
`main`, the same copy the manager distributes; they are not committed, because `.agent/`
is git-ignored. If your local `main` differs from GitHub's, it warns: update `main` and run
it again. If the folder has no git repository, it
creates one on `main`. In a repository with no commits yet, it commits the kit files as the
first commit on `main`, so task branches have a base. Then it turns on the pre-commit hook
(secret scan and `scripts/check.sh`).

It also sets a push URL that cannot work (`remote.origin.pushurl` is `no_push`), so an
agent's push fails however the command is spelled. You add the real remote and push from
your own terminal, naming the URL:

```bash
git -C ~/Developer/<project> remote set-url origin <url>
```

```bash
git -C ~/Developer/<project> push "$(git -C ~/Developer/<project> remote get-url origin)" <branch>
```

`git remote add` refuses once the push URL is set; use `set-url` as above.

The project gets `.github/workflows/checks.yml`, which runs the secret scan and
`scripts/check.sh` again on every pull request. Add the steps that install the project's
language and tools to it during design.

Before the build starts, turn on branch protection for `main` on GitHub (a branch protection
rule or a ruleset): require a pull request before merging, require the "checks" status
check, block force pushes and block deletion. It must bind you too, because agents use your
git credentials and you are the admin: in a branch protection rule, turn on "Do not allow
bypassing the above settings"; in a ruleset, leave yourself and your roles off the bypass
list. The build loop runs `scripts/check-branch-protection.sh` before any task and refuses
to start until `main` is protected that way (UD-10).

A private repository needs a paid GitHub plan (Pro or above) for branch protection; on
GitHub Free only public repositories have it. The kit depends on that plan for private
projects. It reads the protection through `gh`, so install the GitHub CLI and run
`gh auth login` once. Setup with no remote yet only says the check is pending.

### 2. Design the project

Open a session in `~/Developer/<project>` on Opus and use the `designer` skill. The designer
works with the user on the PRD, the design, the project setup, the runbook, the README, the
task list and the done checklist. When the designer asks for versions, answer from
`management/stack.md`. If nothing similar is listed there, you draft the version.

The designer writes `scripts/check.sh` so that it passes before any code exists, and
commits the design on a design branch. Review it locally, push it, open a pull request and
merge it once the "checks" job passes; the build starts from `main`.

### 3. Copy the stack templates

Once the design has chosen the stack, copy its starting files into the project's repo root.
The "Stack templates" list in `management/stack.md` shows which templates exist.
For Python:

```bash
cp quickstart/stack-templates/python/ruff.toml ~/Developer/<project>/
```

The project commits its copy.

### 4. Add the project to dev-toolkit

Add a section for the project to `management/projects.md`, using the fields in
[docs/design.md](docs/design.md#projectsmd).

### 5. Start the build

Approve the task list and the done checklist from your own terminal (the kit refuses
agents this step):

```bash
bash ~/.claude/agent-kit/approve.sh ~/Developer/<project>
```

Then the user starts the build loop in the
project with the `agent-loop` skill.

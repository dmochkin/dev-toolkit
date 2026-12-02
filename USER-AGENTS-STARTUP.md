# Startup

How to start a new project in `~/Developer` with the agent kit. Run every command from the
dev-toolkit folder. `<project>` is the new project's folder name.

## Once per machine: install the kit's global part

Adds the kit's guards (hooks and deny rules) to `~/.claude/settings.json`. The user runs this,
because agents never change Claude settings. It needs `jq`.

```bash
bash quickstart/ai-agent-blueprint/global/install.sh
```

The script backs up `~/.claude/settings.json` first and merges into it. It prints the command
to undo the run. Start a new session afterwards, so the guards take effect.

## For each new project

### 1. Create the project from the kit

```bash
bash quickstart/ai-agent-blueprint/project-template/setup-project.sh ~/Developer/<project>
```

This copies the kit's project files, never overwriting a file that already exists, and adds
the kit's lines to `.gitignore`, including `.agent/`. If the folder has no git repository, it
creates one on `main`. It turns on the pre-commit hook (secret scan and `scripts/check.sh`).

### 2. Copy the rules

```bash
cp rules/*.md ~/Developer/<project>/.agent/
```

The project's agents work from these copies: `coding-style.md`, `user-decisions.md`,
`discarded-rules.md` and `stack.md`. They are not committed, because `.agent/` is git-ignored.

### 3. Design the project

Open a session in `~/Developer/<project>` on Opus and use the `designer` skill. The designer
works with the user on the PRD, the design, the project setup, the runbook, the README, the
task list and the done checklist. Versions come from `.agent/stack.md`.

### 4. Copy the stack templates

Once the design has chosen the stack, copy its starting files into the project's repo root.
The designer sees which templates exist in the "Stack templates" list of `.agent/stack.md`.
For Python:

```bash
cp quickstart/stack-templates/python/ruff.toml ~/Developer/<project>/
```

The project commits its copy.

### 5. Add the project to dev-toolkit

Add a section for the project to `management/projects.md`, using the fields in
[docs/design.md](docs/design.md#projectsmd).

### 6. Start the build

When the task list and the done checklist are approved, the user starts the build loop in the
project with the `agent-loop` skill.

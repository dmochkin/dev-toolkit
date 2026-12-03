# Task list

Built with the user from docs/prd.md and docs/design.md. No work starts until the user
has approved this list AND the done checklist: the user runs
`bash ~/.claude/agent-kit/approve.sh` in the project, which writes `.agent/approved.md`.
Agents cannot write that file.

Rules:
- One module per task, small enough for a short review. One branch per task.
- A task lists what it depends on, so blocked work can be skipped while other work continues.
- A task lists the PRD requirements it builds. Each one gets at least one test named after
  its id, which is how the spec check finds it (`bash scripts/requirement-tests.sh`).
- Status is one of: todo, in progress, in review, blocked (stopped on a question),
  ready to merge (finished, waiting for the user's merge), done (merged; only the
  orchestrator sets it).

Format:

```
## T-01 · Project skeleton
- Module: setup
- Branch: t-01-project-skeleton
- Depends on: nothing
- Requirements: R-01, R-02 (from docs/prd.md; "none" for pure setup)
- Status: todo
- Description: what to build, in a few lines, pointing to the design doc section.
```

## Tasks

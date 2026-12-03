# Done checklist

A task is done only when every item is true. Built and approved with the user before work starts.
Add project-specific items at the bottom.

The user approves it together with the task list (`.agent/approved.md`).

- [ ] Built as written in docs/design.md (or as the user decided, recorded in questions.md).
- [ ] Every requirement the task lists has a test named after its id
      (`bash scripts/requirement-tests.sh <ids>` passes), and the orchestrator checked that
      each listed test checks what docs/prd.md says.
- [ ] Tests written for the new code, and `bash scripts/check.sh` passes.
- [ ] No open questions left for this task.
- [ ] Reviewer approved (Sonnet rounds), and the final Opus pass findings are fixed.
- [ ] Code reads clearly without its comments; names say what things are.
- [ ] Runbook updated: every new step, command and flag explained in plain language.
- [ ] README updated if setup or usage changed.
- [ ] Work log entry written, including usage and any model switches.
- [ ] Committed on the task's own branch. Nothing pushed.
- [ ] User reviewed and approved (the user pushes).

## Project-specific

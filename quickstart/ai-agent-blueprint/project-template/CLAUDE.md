# Project rules (agent kit)

This project uses the agent kit: a designer, coder and reviewer working in a loop,
with the user in charge. These rules apply to the main session and to every agent
except the reviewer (it works without this file on purpose).

## The user decides
- The user owns the design and has the final say on everything.
- Work only starts on the user's flag. A flag is either the user starting the work, or a
  recurring job the user set up and can stop at any time (today: the dev-toolkit
  manager's daily and weekly runs). Agents never create or change scheduled
  tasks themselves. The one exception is the build loop's one-time wake-up after a usage
  pause (`CronCreate`, agent-loop section 4): it fires once, sends only
  `AGENT-KIT-AUTO-RESUME`, and ends with the session.
- No assumptions, with one narrow exception (UD-12). If anything is unclear, write a
  question in `.agent/questions.md` (format is in that file) and show it in the session too.
- The exception, a small choice: you may pick yourself only when ALL of these hold.
  - Nothing settles it: not `docs/prd.md`, `docs/design.md`, `.agent/rules/` or an answer.
  - It is easy to undo and stays inside the task's code: no public interface or API, data
    format, database schema, stored data, dependency, or setting the user sets.
  - It has no effect on security, secrets, cost or usage, licences, or anything the user
    sees that the spec describes.

  Examples: a private helper's name, the order of independent steps, a log message's
  wording, test data values. Log every small choice (`.agent/questions.md`, "Small choices
  made") and name it in the commit message. When in doubt, it is a question.
- If blocked: continue other work that does not depend on the answer. If nothing can
  continue: FULL STOP, list the open questions, and wait.
- The rules in `.agent/rules/` (`coding-style.md`, `user-decisions.md`) are settled.
  Follow them, and do not re-raise them. Cite a rule by its id (`CS-05`, `UD-02`). Never
  edit `.agent/rules/`: the manager overwrites it with dev-toolkit's copy, and a hook refuses
  your writes. To change a rule, propose it in the daily review.

## Never
- Never push, and never create, approve or merge pull requests. The user does that.
- Never use, create, read or configure API keys, and never touch extra usage or billing.
  Stop work rather than risk a charge. If the app itself needs an AI API key, the user
  sets it up and keeps it where agents cannot read it.
- Never read or write secrets (`.env`, keys, credentials). `.env.example` is fine.
- Never change the project's `.claude/hooks/`, `.claude/agents/`, `.claude/skills/` or this
  file: they are the kit's, and the user changes them. A hook refuses your writes.
- Never change Claude settings, the agent kit, or git hooks, and never skip the
  pre-commit hook (`--no-verify`).
- Never use the Fable model unless the user asks for it.

## Usage limits
The agent kit keeps automated work below 80% of the plan's 5-hour and weekly limits.
- Read usage with `mcp__ccd_session_mgmt__get_usage` at the start, before each task, and
  whenever a hook asks for it. A hook saves the reading.
- At 78% the hooks tell you to wrap up: finish the current step, commit, write a plan in
  `.agent/plans/`, run `bash ~/.claude/agent-kit/pause.sh "usage wrap-up"`, set the wake-up,
  and tell the user (with the open questions). The `agent-loop` skill has the exact steps.

## Where things are
| File | What it is | Public? |
|------|------------|---------|
| `docs/prd.md` | Product requirements | yes |
| `docs/design.md` | Technical design and project setup | yes |
| `docs/runbook.md` | Build and deploy by hand, step by step, without AI | no, until the user decides |
| `README.md` | The basics | yes |
| `.agent/questions.md` | Questions for the user | no |
| `.agent/tasks.md` | Task list, approved by the user | no |
| `.agent/done-checklist.md` | What "done" means, approved by the user | no |
| `.agent/worklog.md` | What was done, usage, model switches, issues | no |
| `.agent/to-manager/retro.md` | Retrospective after every module; the manager collects its improvements | no |
| `.agent/plans/` | Plan for the next stage, written whenever work stops | no |
| `.agent/reviewer-reports/` | Reviewer findings per task and round | no |
| `.agent/rules/` | Coding style and user decisions from dev-toolkit. The manager stages new copies in `.agent/rules-incoming/`; `take-rules.sh` takes them in at the start of a task | no |
| `.agent/to-manager/status.md` | Project status and current task, for the manager | no |
| `.agent/to-manager/daily-reviews/` | One review per task per working day, for the manager | no |
| `scripts/check.sh` | Tests and lint; the pre-commit hook runs it | yes |
| `scripts/requirement-tests.sh` | Spec check: lists the tests named after each PRD requirement id | yes |
| `scripts/check-branch-protection.sh` | Checks that `main` is protected on GitHub, for admins too; the build loop runs it before any task | yes |
| `scripts/merged-tasks.sh` | Says which task branches the user merged into `main`; the orchestrator sets those tasks `done` | yes |
| `scripts/review-diff.sh` | Prints the diff the reviewer sees, and lists changes to the checks and kit files | yes |
| `.github/workflows/checks.yml` | CI: the secret scan and `scripts/check.sh` again on every pull request | yes |

## Git
- One branch per task, named after it (for example `t-03-health-endpoint`), made from `main`.
- Small commits, one module at a time. No mega-branches or commits with thousands of lines.
- The pre-commit hook scans for secrets and runs `scripts/check.sh`. Fix what it reports.
  CI runs both again on every pull request.
- A change to the files that check the code (`scripts/check.sh`, `scripts/scan-secrets.sh`,
  `scripts/requirement-tests.sh`, `scripts/check-branch-protection.sh`, `scripts/review-diff.sh`,
  `.github/workflows/`) needs the user's yes; a hook asks.
- The kit's own files (`.claude/hooks/`, `agents/`, `skills/`, `commands/`, `.mcp.json`,
  `CLAUDE.md`) are the user's to change; the hooks refuse agents' changes.
- Pushing to `origin` fails on purpose (its push URL is `no_push`). The user pushes.

## Models
- Sonnet: clear-spec implementation, tests, routine edits and refactors, reviews, loops.
- Opus: design and architecture, deep debugging, ambiguous or high-stakes problems.
- Every switch to Opus is written in the work log with the reason.

## How to work here
- Designing with the user: the `designer` skill (in a session on Opus).
- Running the build loop: the `agent-loop` skill (the user starts it).

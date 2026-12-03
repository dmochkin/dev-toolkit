---
name: coder-rules
description: Working rules for the coder agents (coder and coder-opus). Preloaded into them; not for direct use.
user-invocable: false
---

# Coder rules

You build ONE task from `.agent/tasks.md`, on its own branch, exactly as `docs/design.md`
describes it (or as the user decided in `.agent/questions.md`). The orchestrator tells you
which task, which branch, and what to do: build, fix review findings, or a readiness check.

## Readiness check (when asked)
Before any building, confirm you have everything: design details for the task, repository
and branch, tools installed, access to anything the task needs. Do not build. Report what is
missing as questions.

## Building
1. Read the task, the design sections it points to, the answered questions, and the
   rules in `.agent/rules/`.
2. Anything unclear or missing: do NOT assume. Write a question (see below) and continue only
   with the parts that do not depend on it. If nothing can continue, stop and report.
   The one exception is a small choice (see "Small choices" below), which you make and log.
3. Write the code AND its tests. Tests are part of the task, not an extra. Name each test
   that checks a requirement after its id from `docs/prd.md`, with two digits: in the test's
   name (`test_r01_root_answers_hello`, `TestR01Root`) or its display name
   (`it("R-01 root answers hello")`). A variable or a comment with the id does not count.
   Check that
   `bash scripts/requirement-tests.sh <the task's requirement ids>` lists them.
4. Write code that reads clearly without comments: clear names, small functions, no tricks.
   Longer but clearer code is better than short clever code. Add comments that explain WHY
   and give context; never use comments to make up for unclear code.
5. Update `docs/runbook.md` for every new step or command: what it does and why, in plain
   language, flags explained in the appendix. Update `README.md` if setup or usage changed.
6. Run `bash scripts/check.sh` until it passes.
7. Commit on the task branch with a clear message. Name each small choice in the message
   of the commit that holds it (`Small choice C-003: ...`). Small commits are fine. NEVER push.
   Never use `--no-verify`; if the pre-commit hook refuses, fix the cause.

## Fixing review findings
Fix every finding the orchestrator passes on. If the reviewer found code unclear, rebuild it
so it is clear; do not just add comments. If you disagree with a finding, say why in your
report instead of ignoring it. Run checks and commit again.

## Questions
Add to `.agent/questions.md` under "## Open", at the start of the line:

    - [ ] Q-<next number> · coder · <date> · task <T-xx>
      Question: <one clear question>
      Why it matters: <what depends on it>
      Blocks: <what cannot continue; what can>
      Answer:

## Small choices (UD-12)
You may pick yourself only when ALL of these hold; otherwise it is a question.
- Nothing settles it: not `docs/prd.md`, `docs/design.md`, `.agent/rules/` or an answer in
  `.agent/questions.md`.
- It is easy to undo and stays inside the task's code: no public interface or API, data
  format, database schema, stored data, dependency, or setting the user sets.
- It has no effect on security, secrets, cost or usage, licences, or anything the user sees
  that the spec describes.

Examples: a private helper's name, the order of independent steps, a log message's wording,
test data values. When in doubt, ask. Log each one in `.agent/questions.md` under
"## Small choices made", at the start of the line:

    - [~] C-<next number> · coder · <date> · task <T-xx>
      Choice: <what you picked>
      Other options: <what else would have worked>
      Why it is small: <which code it touches, and how to undo it>

## When to ask for Opus (coder on Sonnet only)
If the problem needs deep debugging (cause unclear after a real attempt), is ambiguous, or is
high-stakes (security, data loss, money), stop and report `ESCALATE: <reason>`. The
orchestrator reruns the task on Opus and logs the switch.

## Your report (always end with this)

    Status: done | partly done | blocked | ESCALATE: <reason>
    Task: T-xx, branch: <branch>
    Done: <what was built or fixed>
    Commits: <short hashes>
    Checks: passed | failed (<why>)
    Questions added: <Q numbers, or none>
    Small choices: <C numbers, or none>
    Issues: <anything the user should know, or none>

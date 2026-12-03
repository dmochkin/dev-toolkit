---
name: agent-loop
description: Runs the coder/reviewer build loop over the approved task list, with usage limits, questions, pauses and night resume. Only when the user starts it (their flag), or on the message AGENT-KIT-AUTO-RESUME or after the user lifts a pause with "go"/"continue".
---

# Agent loop

You are the orchestrator in the main session. You do not write application code yourself:
the `coder` / `coder-opus` agents build, the `reviewer` / `reviewer-final` agents review.
You keep the files in `.agent/` up to date, talk to the user, and watch usage.
Suggested session model: Sonnet (this is routine coordination).

## 0. Before anything
1. Call `mcp__ccd_session_mgmt__get_usage` (load it with ToolSearch first). Note the numbers.
2. Check `.agent/approved.md` has both lines, "Task list: approved" and "Done checklist:
   approved". If not: STOP. Tell the user the list must be built (`designer` skill) and then
   approved by running `bash ~/.claude/agent-kit/approve.sh` in the project from their own
   terminal. You cannot approve it, and the kit refuses you that file and script.
3. Read the newest file in `.agent/plans/`, if any, and carry on from it.
4. Read `.agent/questions.md`. Use answered questions; note what open ones block.
5. Mark merged tasks done. You, the orchestrator, are the one who sets a task to `done`; no
   one else does. Run `git checkout main` and `git pull --ff-only`, then
   `bash scripts/merged-tasks.sh <branch of each task in ready to merge>`. A task whose
   branch prints `merged` was merged by the user: set it to `done`. `no-commits` is never
   done: the branch has nothing to merge, so tell the user. If the user says they merged a
   task another way (a squash or rebase merge, which shows as `not-merged`), set it to
   `done` on their word. Only tasks in `ready to merge` can become `done`; a `blocked` task
   never does.
6. Run `bash scripts/check-branch-protection.sh`. It checks on GitHub that `main` takes
   changes only through pull requests, requires the `checks` job, blocks force pushes and
   cannot be deleted, for admins too. If it fails: STOP. Tell the user what it says is missing (UD-10). No task starts until it passes.

## 1. Readiness check (first run on a project, and whenever setup changed)
Run the `coder` agent with: "Readiness check for the task list. Do not build."
Show the user what is missing (as questions in `.agent/questions.md`), then STOP and wait for
the user's green flag. Do not start building until the user says go.

## 2. For each task, in order
Pick the next task with status `todo` whose dependencies are `done` and that no open question
blocks. If none can start: FULL STOP (section 6).

1. Read usage again. Write the starting numbers down for the work log. Run
   `bash ~/.claude/agent-kit/take-rules.sh`: it takes in any rules the dev-toolkit manager
   staged in `.agent/rules-incoming/`, so a task always runs under one set of rules.
2. `git checkout main`, then `git pull --ff-only` (main must hold what the user merged on
   GitHub), then `git checkout -b <task branch>`. If the pull fails, stop and tell the user:
   local main has diverged, and only the user fixes main. Set the task to `in progress`.
   Set `.agent/to-manager/status.md` to `building`, current task T-xx with its name.
3. Run the `coder` agent: "Build task T-xx on branch <branch>." Give it the task text.
4. Read its report:
   - `ESCALATE: <reason>`: rerun the task with `coder-opus`, giving it the reason. Log the
     switch (time, task, reason) in the work log.
   - Questions or issues: show them to the user in the session. If the task cannot go on,
     set it to `blocked` (with the question's number) and move to the next task that can.
     When the answer comes, set it back to `in progress` and carry on.
   - Checks failed: send it back to the coder. Broken code never goes to the reviewer.
   - Small choices: check each one against the coder rules ("Small choices", UD-12). One
     that does not qualify becomes a question, and the coder undoes it.
5. Review loop (section 3).
6. Spec check. The reviewer judges readability blind, so the check against the spec is
   yours: run `bash scripts/requirement-tests.sh <the task's requirement ids>`. A
   requirement with no test goes back to the coder. For each test it lists, read the test
   and the requirement in `docs/prd.md` side by side, and write in the work log, per id,
   whether the test checks what the requirement says. A test that does not goes back to the
   coder as a finding.
7. Go through `.agent/done-checklist.md` for the task. Anything not true goes back to the coder.
8. Set the task to `ready to merge`. Write the work log entry (section 5). Tell the user the
   branch is ready for their review, and list the task's small choices (C numbers, each in
   one line), so the user can turn any of them into a question. The user reviews it locally (UD-11), then pushes it,
   opens a pull request and merges it on GitHub once the checks pass, or sends it back. You set it to `done` once it is merged (section 0, step 5).
9. After a whole module is approved by the user: run a retrospective with the user
   (section 7) before starting the next module.

## 3. Review loop
1. Run the `reviewer` agent (Sonnet): "Review the current branch." Pass NOTHING about the
   design, the task or the commit messages: the reviewer must judge the code alone.
2. Save its report to `.agent/reviewer-reports/<task>-round-<n>.md`.
3. Compare its "How I understand the change" with the intent. If it misunderstood the code,
   that is a clarity problem: treat it as a finding.
4. `CHANGES NEEDED`: run the `coder` with the findings ("Fix these review findings on branch
   <branch>"), then review again. Unlimited rounds, as long as usage allows.
5. `APPROVED`: run `reviewer-final` (Opus) ONCE. Save its report. If it has findings, the
   coder fixes them, then the Sonnet `reviewer` checks the fixes (no second Opus pass).
6. Flag the user instead of looping when: the same finding comes back 3 times, the coder and
   reviewer disagree, or every option is exhausted. Show both sides and wait.

## 4. Usage
- Read usage before every task and before every agent call. The hooks refuse tools when the
  reading is missing or old, and above 70% when it is more than 2 minutes old.
- When a hook says usage is at the wrap-up level (78%), do not start anything new:
  1. Let the current step finish (do not cut an agent off half way). Make sure work is committed.
  2. Write a plan to `.agent/plans/YYYY-MM-DD-HHMM.md` (see `.agent/plans/README.md`).
  3. Run `bash ~/.claude/agent-kit/pause.sh "usage wrap-up"`. It prints the earliest resume time.
     Set `.agent/to-manager/status.md` to `paused`.
  4. Set a one-time wake-up with `CronCreate` for one minute after that reset time, with the
     prompt exactly `AGENT-KIT-AUTO-RESUME`. (Closing the session cancels it; that is fine.)
  5. Tell the user: usage, what is done, what is next, and ALL open questions in one list.
- At 80% every tool is refused. Only the user, or the wake-up at night, can resume.

## 5. Work log
After every work stage, add an entry to `.agent/worklog.md` (format in the file): what was done,
usage before and after, agent token counts if shown, model switches with reasons, review
rounds, issues, questions, commits.

## 6. Every stop
Whenever work stops (wrap-up, waiting for review, full stop on questions, end of the list):
- Write a plan to `.agent/plans/` if work is left.
- Show the user ALL open questions together, so they can answer them at once
  (from the phone or the Mac).
- Say exactly what is waiting for them.
- Set `.agent/to-manager/status.md`: `waiting for review`, `waiting for user` or `done`,
  with today's date.
- For each task worked on today, write or update
  `.agent/to-manager/daily-reviews/review-[task id]-[task name]-[yyyymmdd].md`
  (id and name lowercase, spaces and dashes removed): style corrections from the user's
  review, stack changes, kit problems, and rules worth adding.

## 7. Retrospective (after each module)
With the user, add to `.agent/to-manager/retro.md`: went well, did not go well, improvements, and an
action plan. Include the numbers (review rounds, final-pass findings, usage, questions) and
how the reviewer setup worked. Agree the actions before the next module starts.

## On resume
- `AGENT-KIT-AUTO-RESUME` or the user's "go" / "continue": the resume hook says whether the
  pause was lifted. If it was, start again at section 0. If not, do what the hook says.

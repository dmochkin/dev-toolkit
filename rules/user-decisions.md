# User decisions

Decisions the user has accepted for all projects. They are settled: don't raise them again
in reviews. A decision changes only with the user's approval; its old wording then goes on
dev-toolkit's discarded list.

Every decision has an id, such as UD-02, and is cited by it. An id never changes and is never
reused: a changed decision keeps its id, and the id of a removed one is retired for good. A
new decision goes at the end and takes the next free id. The master copy in dev-toolkit
always wins; projects get it as a plain copy.

Next free id: UD-12

## UD-01. Budget: zero spend

The cardinal rule. It overrides every other rule and instruction.

- The budget is always $0 of $0. Claude, and any other AI or agent, never takes an action
  that forces a spend above $0, that is, anything outside the limits the already-paid
  subscription provides.
- No extra usage, usage credits, paid APIs, paid tools or purchases.
- If a step would cost money, stop and tell the user instead.
- The one exception: an app that itself calls an AI API (for example a chatbot). Only the
  user sets up that API usage, its key and its budget. Agents never create, read or use the
  key, and it is kept where agents cannot read it.

## UD-02. Pin every version exactly

Packages, base images and tools are pinned to an exact version, never a moving tag.

- During design, the user gives the version from dev-toolkit's stack list. If nothing
  similar is listed, the user drafts the version. After design, the project's own pin files
  are the source.
- Reason: every run on every machine uses the same versions, and upgrades happen on purpose,
  in a stack migration.

## UD-03. Ship a .dockerignore

Every project with a Docker build has a `.dockerignore`.

- Reason: it keeps files that the image doesn't need out of the build context.
- Source: Docker's build best practices, "Exclude with .dockerignore"
  (https://docs.docker.com/build/building/best-practices/).

## UD-04. Run checks in Docker

Tests, lint and format checks run inside a Docker container, not on the host.

- Reasons:
  1. The checks image pins the tool versions, so every run on any machine uses exactly
     those versions.
  2. Nothing is installed on the host except Docker images.
  3. The checks run in the same Linux image the app runs in, so differences between the host
     and Linux (filename case, system libraries) show up in the checks.
- Cost: Docker must be running for checks, and commits, to pass.

## UD-05. Run containers as non-root

Containers run as a non-root user.

- Reason: if someone breaks into the app, a non-root user limits what they can do inside
  the container. It costs about two lines in the `Dockerfile`.
- Source: Docker's build best practices, "USER"
  (https://docs.docker.com/build/building/best-practices/).

## UD-06. Rules are distributed by plain overwrite

The manager overwrites each project's `.agent/rules/` with dev-toolkit's copy. Local
additions in a project are dropped, never merged.

- Every rule has a stable id (`CS-05`, `UD-02`) that never changes and is never reused, so
  a rule is cited the same way everywhere.
- A project that needs a rule proposes it in the daily review; the user decides, and the
  rule then lives in dev-toolkit for every project.
- Decided: 2026-12-02 (review finding M5).
- Reason: one master copy cannot drift. A merge has to guess which copy wins, and a guess
  is an assumption.

## UD-07. Spec check by requirement ids

Each requirement in `docs/prd.md` has an id (`R-01`), and the tests that check it carry the
id in their name. The orchestrator maps the tests to the PRD with
`scripts/requirement-tests.sh` and checks that they test what the requirement says.

- No third agent reads the PRD and the code to compare them.
- Decided: 2026-12-02 (review finding L3).
- Reasons: a missing test shows up by id, without a model's judgment; and a third agent
  would cost usage on every task.

## UD-08. The weekly subscription check may stop all work

The manager's weekly subscription check keeps the power to write `management/STOP.md`,
which stops automated work in every project until the user removes it.

- The order stays: write the finding to its file, notify the user, and write `STOP.md`
  last, so the user always knows why work stopped.
- Decided: 2026-12-02 (review finding Z1).
- Reason: a change in the subscription can cost money (UD-01). Stopping first and asking
  costs only time.

## UD-09. The kit runs on macOS and Linux

The agent kit, its hooks, the project template and the manager's scripts work on macOS and
on Linux, and all tests run on Linux in CI.

- Scripts use only commands that work on both: no BSD-only `date` or `sed -i ''`, and
  macOS-only commands (`osascript`) behind a platform check.
- Windows is a future improvement, not supported today.
- Decided: 2026-12-02.
- Reasons: the kit must be able to move to Linux, and CI runners are Linux.

## UD-10. Branch protection on main, checked before work starts

The user sets up branch protection on `main` before any work starts in a repository, and the
kit enforces it: changes reach `main` only through a pull request the user merges on GitHub,
the `checks` CI job must pass, force pushes are blocked, and `main` cannot be deleted. The
protection binds the user too (no admin bypass), because agents use the user's git
credentials.

- The build loop runs `scripts/check-branch-protection.sh` before any task. If protection
  is off, or cannot be read (no remote, `gh` missing or not logged in), it stops and says
  what is missing. Setup with no remote yet is fine; the first task is not.
- Because the check enforces it, reviews do not raise a missing branch protection as a risk.
- Private repositories need a paid GitHub plan (Pro or above) for branch protection. The
  user has GitHub Pro (confirmed 2026-12-03), already paid, so this costs nothing extra
  (UD-01); some projects are private, some public.
- A local check that refuses changes to `main` is optional. The kit's hooks refuse the
  common ways; branch protection is the guarantee.
- Decided: 2026-12-02.
- Reason: GitHub enforces it for every client, which no local check can do; checking it
  before work starts makes sure that guarantee is really there.

## UD-11. The user reviews code locally, before pushing

The user reviews each branch on their own computer (its diff against `main`), and only then
pushes it, opens a pull request and merges it on GitHub. The pull request is for CI and the
merge, not for the review.

- Agents never read or write pull requests; nothing in the kit depends on a review on
  GitHub.
- Decided: 2026-12-03 (review finding L6).
- Reason: the user's review comes before anything leaves the computer.

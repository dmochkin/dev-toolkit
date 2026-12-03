# User decisions

Decisions the user has accepted for all projects. They are settled: don't raise them again
in reviews. A decision changes only with the user's approval; its old wording then goes on
dev-toolkit's discarded list.

Every decision has an id, such as UD-02, and is cited by it. An id never changes and is never
reused: a changed decision keeps its id, and the id of a removed one is retired for good. A
new decision goes at the end and takes the next free id. The master copy in dev-toolkit
always wins; projects get it as a plain copy.

Next free id: UD-06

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

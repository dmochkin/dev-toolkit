# Design: <project name>

Technical design, written by the designer agent with the user. The user owns the design
and has the final say. The coder builds from this document; it never guesses what is missing.
Status: draft | approved by user on <date>

## Overview
How the system works, in a few paragraphs, and why it is built this way.

## Architecture
Parts of the system and how they talk to each other. A simple diagram is welcome.

## Modules
One section per module, in build order. Each becomes one or more tasks in .agent/tasks.md.

### Module: <name>
- Purpose:
- Covers requirements: R-01, R-02
- Interfaces: inputs, outputs, endpoints, file formats
- Data:
- Error handling:
- Tests: what must be tested

## Project setup
Decided with the user. Also written step by step, for humans, in docs/runbook.md.
- Repository: <GitHub URL>, default branch `main`. Agents commit locally; the user pushes.
- Environments: test (<where, how>), production (<where, how>).
- Software to install (the user approves each install): <name, version, why>.
- Secrets: what the app needs, where the USER keeps them (outside the repo). Agents never read them.
- Test and lint command (goes in scripts/check.sh): <command>
- How to run locally: <command>

## Decisions
| Date | Decision | Why | Decided by |
|------|----------|-----|------------|

## Risks and open points

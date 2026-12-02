# Runbook: <project name>

How to build, run and deploy this project by hand, without AI. Following it also saves
tokens when redeploying. Private (in `.gitignore`) until the user decides to publish it.

Write for someone who has never seen the project: every step says what it does and why,
one command at a time, in plain language. Flags are explained in the appendix, not inline.

## What this is and why
What the project does, who it is for, and why it exists.

## Software specs
| Software | Version | What it is used for |
|----------|---------|---------------------|

## Steps

### 1. <Step name>
Why: <why this step is needed>

```bash
<one command>
```

What it does: <plain language explanation of the result>

## Deploying
Same format: test environment first, then production.

## When things go wrong
Common problems, how to recognise them, and what to do.

## Appendix: flags
| Command | Flag | Meaning |
|---------|------|---------|
| docker run | `-d` | Runs the container in the background ("detached"), so the terminal stays free. |
| docker run | `--rm` | Deletes the container when it stops, so old containers do not pile up. |

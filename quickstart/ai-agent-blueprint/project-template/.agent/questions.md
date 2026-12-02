# Questions

Questions from the agents for the user. This file is private (in `.gitignore`).

- An open question starts with `- [ ]`. The agent kit counts these for notifications.
- The user writes the answer on the `Answer:` line (or answers in the session; the agent copies it here).
- Once the answer has been used, the agent ticks it: `- [x]`.
- Never guess an answer. If a question blocks work, say which task it blocks.

Format (shown indented here so this example is not counted as an open question;
real questions start at the beginning of the line):

```
  - [ ] Q-001 · coder · 2026-12-01 · task T-03
    Question: Which port should the web app listen on?
    Why it matters: the Dockerfile and the runbook both need it.
    Blocks: T-03 (other tasks can continue)
    Answer:
```

## Open

## Answered

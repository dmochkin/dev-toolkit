#!/bin/bash
# The project's tests and lint, in one command. The pre-commit hook runs this before
# every commit, and agents run it before handing work to the reviewer.
#
# Fill this in with the user while writing docs/design.md, for example:
#   docker compose run --rm app npm test
#   docker compose run --rm app npm run lint
# Until then it fails on purpose, so nothing is committed untested.

set -euo pipefail

echo "scripts/check.sh is not set up yet: add the project's test and lint commands." >&2
exit 1

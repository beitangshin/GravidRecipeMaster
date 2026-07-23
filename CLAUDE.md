# Agent working rules for this repo

- Never run `git push` or create/update a GitHub release (`gh release create/delete`,
  or any equivalent) without asking first and getting an explicit yes. Building
  locally, committing, and testing are fine without asking; anything that
  publishes somewhere is not.
- Do not write unit tests (or any other automated test files) and do not
  proactively run the existing test suite/smoke tests, unless the user
  explicitly asks for it in that turn.

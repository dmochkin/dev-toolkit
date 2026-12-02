# Coding style handbook

For the user, coders and reviewers. Reviewers judge code against these rules, not their own taste.
Every retrospective adds the style corrections from the user's code review here.

## 1. Convention first
- The baseline is always the common convention of the project's stack and language:
  Python (PEP 8, pytest), Java/Spring, TypeScript/React, Go, Docker, Compose, shell, and so on.
- When this handbook and a convention differ, this handbook wins, and it says so.
- Naming follows the current language's convention. For example, Python uses `snake_case`
  functions and `UPPER_CASE` constants, Java uses `camelCase` methods, and Go uses
  exported `PascalCase`. The meaning rules in section 3 apply in every language.
- Framework-required names are kept as the framework wants them (e.g. Python `do_GET`,
  Spring `@GetMapping` methods), even when they break the language's usual naming.

## 2. Readable top to bottom
- Write one step per line, with named values. Do not stack calls like `a(b(c(x)))`.
  ```python
  port = read_port(os.environ)
  server = create_server(port)
  serve_until_interrupted(server)
  ```
- No one-line wrapper functions that exist only to hold a comment. Inline the expression,
  and pin the behaviour with a named test.
- A function's name says what it does, so it needs no comment
  (`serve_until_interrupted`, not `run` + "# Ctrl+C is normal").
- Comments say why, never who decided ("user decision" is not a reason).

## 3. Names say plainly what things are
- Values are nouns (`BIND_HOST`, `DEFAULT_PORT`). Yes/no flags read like statements
  (`DEBUG`, `isEnabled`), in the language's own case style.
- Names of services, containers and files say their role
  (`app-for-container-tests`, not `app-under-test`, which reads like a separate test app).
- Use the terms of the field ("host", not "the Mac").

## 4. Tests are the specification
- One named test per distinct behaviour. Never put several independent scenarios in one
  test loop, or in one large helper that asserts everything at once: when a test fails, its
  name alone must say which behaviour broke.
- An unusual rule gets its own named test (`test_root_with_query_string_answers_404`),
  rather than a helper or a comment.
- A test helper may hide only details that don't matter to the case, such as filling
  required fields with default or dummy values, so only the values that matter stay visible
  in the test (Google's software engineering guidance).
- No "Mystery Guest": a helper never hides the test's own arrange, act or assert steps.
  If a reader has to jump to another function to see why a test passes or fails, inline it.
  In tests, readability beats DRY.
- Label unusual test cases (`pytest.param("٣", id="non-ascii-digit")`, or `@DisplayName`
  in JUnit).
- Settle a disputed finding by running something (a test, the library source, a loop of
  runs), never by argument.

## 5. Versions
- Pin every version exactly: packages, base images and tools. No moving tags
  (`python:3.15.2-slim`, not `python:3.15-slim`).
- Versions come from `stack.md`. An upgrade is done on purpose and rolled out
  to all repos together.

## 6. Setup before code
- All installs (image pulls, packages, tools) happen in a setup step before any coding task.
- Runbook and README describe only what exists and works today.

## Changelog
- 2026-12-01: first draft, from the hello-world agent-kit test (T-01 review).
- 2026-12-01: section 4, the user's test rules: one named test per behaviour, helpers only
  for irrelevant details, no Mystery Guest.
- 2026-12-02: moved into dev-toolkit as `rules/coding-style.md`; version examples updated to
  Python 3.15.2.

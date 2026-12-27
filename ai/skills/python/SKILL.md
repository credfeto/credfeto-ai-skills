---
name: credfeto-python
description: Configure Python projects with isolated virtual environments, target only Python 3 (latest stable release), write idiomatic, modular, testable Python, comment the sort order of every list, and cover input-handling code with Hypothesis property-based tests and time-boxed Atheris fuzzing, and mutation test changed code with mutmut (or cosmic-ray where mutmut cannot run). Use whenever a pyproject.toml, requirements.txt, setup.py, setup.cfg, or .py file is present, or Python work is being done.
---

# Python Conventions

## Virtual Environments (MANDATORY)

- Every Python project must use an isolated virtual environment (e.g. `venv`, `virtualenv`, or an equivalent tool-managed environment such as `poetry` or `pipenv`); never install packages into, or otherwise modify, the system Python installation.
- Create the virtual environment inside the project (e.g. `.venv`) and activate it before installing dependencies or running any Python command.
- Never install packages outside an active virtual environment; never pass `--user` or `--break-system-packages` to `pip install` to bypass this.
- Add the virtual environment directory to `.gitignore`; never commit it.

## Python Version (MANDATORY)

- Python 2 is prohibited: never write new Python 2 code, and never add Python 2 tooling, syntax, or dependencies to a project.
- If Python 2 code is encountered, migrate it to Python 3 as part of the current work rather than maintaining or extending it as-is.
- Always target the latest stable Python 3 release available at the time of writing; do not pin to an older Python 3 minor version without a specific, stated justification (e.g. a dependency or runtime constraint).

## Code Style (MANDATORY)

- Generated code must be **Pythonic**: follow PEP 8 and use idiomatic constructs (context managers, comprehensions, generators, dataclasses, `enumerate`/`zip`, f-strings, etc.) rather than direct translations of patterns from other languages.
- Code must be **highly modular**: small, single-responsibility functions, classes, and modules rather than large monolithic ones.
- Code must be written to be **easily testable and mockable**: prefer dependency injection over hard-coded globals/singletons, and keep I/O, network, and filesystem access at the edges so business logic can be tested and mocked in isolation.
- List, tuple and set literals follow the list sort order rule below.

## Parameterised Tests

Prefer parameterised tests over duplicated test methods: each behavioural variant is a data point, not a separate method. Use pytest `parametrize`.

## Obtaining Instances of Types You Cannot Construct or Mock (MANDATORY)

Never obtain an instance of a type by skipping its constructor (for example `object.__new__(cls)`). The object skips its invariants and initialisation, so tests pass against an object that cannot exist in production and the real problem stays hidden. This applies to production code as well as tests.

- **P1.** Look first for a real way to build the type: a public constructor or factory, a builder, or an existing fixture or test helper.
- **P2.** If none exists, stop and ask the human how to get a real instance. Post the question and add the `Blocked` label. In an interactive session, ask in chat and mirror the answer as a comment.
- **P3.** Do not carry on, or write a workaround, until the human has answered, because a workaround written in the meantime is the constructor-bypassing shortcut this rule forbids.

## List Sort Order Comments (MANDATORY)

- **P1.** Every list in code has a comment immediately above it that states its sort order. This covers array and collection literals and initialisers, and lists in configuration files such as YAML, JSON with comments and workflow files.
- **P2.** When adding, removing or editing an entry, keep the list in the order its comment states.
- **P3.** When a list has no sort order comment, first look for an order the list already follows: a priority or precedence field on the entries, an order the consuming code relies on (execution or evaluation order, first match wins), or an order the surrounding code or documentation defines. If one exists, add a comment naming it and keep the list in that order; do not sort it alphabetically.
- **P4.** Only when no defined order exists, add the default comment (alphabetical, ascending, case-insensitive) and sort the list to match.
- **P5.** File formats that cannot hold comments, such as plain JSON, are exempt: keep whatever order the file already has.
- **P6.** MSBuild project files (`.csproj`, `.fsproj`, `.vbproj`, `.props`, `.targets`) are exempt: their item lists are kept ordered by the repository's project-file tooling, so no sort order comment is added to them.

## Property-Based and Fuzz Testing (MANDATORY)

Example-based tests only check the inputs their author thought of. Generated inputs find the boundary values, encodings and malformed shapes nobody listed, which is where parsing and validation bugs, and the security bugs that follow from them, hide. Every repository covers its input-handling code with generated-input tests: property-based tests first, and coverage-guided fuzzing to catch what they miss. Hypothesis and Atheris are the tools to propose; they are not pre-approved, so adding either follows the rule that third-party packages require human approval.

### What to Cover

- Code that accepts input from outside the process: parsers, deserialisers, decoders, validators, protocol and message handlers, file format readers and command-line argument handling.
- Pure functions with a rule that holds for every input: a round trip (encode then decode returns the original), an invariant (output always sorted, never longer than its input), idempotence, or agreement with a simpler reference implementation.
- Code whose only behaviour is calling infrastructure (a database, a network service) is out of scope.

### Property-Based Tests with Hypothesis

Property-based tests are the preferred form, because they run with the rest of the unit tests on every build and catch a regression before merge.

- Put them in the normal test modules, so the normal test run runs them, coverage counts them and a failure fails the build like any other test.
- State each property as a rule checked against the result by an independent oracle: a round trip, an invariant, or a reference model. A property that works out its expected value with the code under test is a tautology.
- Generate the whole documented input domain, boundaries included: empty, `None` where the type allows it, minimum and maximum values, whitespace, non-ASCII text and maximum lengths. Test the rejection of invalid input with a generator of its own rather than leaving it out.
- Build generators from the framework's strategies so it can shrink a failing input to a minimal one. Avoid filters that throw most generated values away, because they slow the run and weaken shrinking; generate the valid shape directly instead.
- Write properties with `@given(<strategies>)`.
- Keep the default `max_examples` (100) or set it in a settings profile; never a time-based limit.
- Hypothesis turns on a built-in `ci` profile when the `CI` environment variable is set, which makes the run derandomised, turns off the example database and prints a `@reproduce_failure` line on failure. Register a profile of your own only to change the example count.
- A failure reports the shrunk failing input. Never catch or rewrap the framework's failure, because that output is what reproduces it. Pin the input with `@example(...)` on the property and, for a bug, an example-based regression test as well. `@reproduce_failure` only works with the Hypothesis version that printed it, so use it only while fixing and never commit it.
- Never commit a fixed seed to make a property pass; a fixed seed belongs only in the regression test written for a finding.
- Add the `.hypothesis/` folder to `.gitignore`.

```python
from hypothesis import example, given, strategies as st


@given(st.text())
@example("")
def test_decode_reverses_encode(text: str) -> None:
    assert decode(encode(text)) == text
```

### Coverage-Guided Fuzzing with Atheris

Coverage-guided fuzzing mutates inputs towards code paths no earlier input reached, so it finds deep parser states that random generation rarely hits. Add a fuzz harness where property-based tests cannot reach: code that reads complex structured or binary input, or code where a property-based finding suggests more remain.

- Put each harness in a `fuzz/` folder that the test runner does not collect, so the normal test run never runs it and coverage is never measured from it.
- Time-box every run: at most 60 seconds per target locally and at most 10 minutes per target in CI. Never start an unbounded run.
- A fuzz run never gates merge: it is never a required check, and its result never blocks a PR.
- Commit a small seed corpus of valid inputs beside the harness. Never commit the corpus a run grows or its crash files; a crash input reaches the repository only inside the regression test written for it.
- Run a harness locally only when the work adds or changes it or the code it targets, or the work item asks for a run.
- Atheris supports Python 3.11 to 3.14 on Linux and macOS. Prebuilt wheels exist only for CPython 3.12 to 3.14 on x86-64 Linux; anywhere else it builds from source and needs clang with libFuzzer. A project whose target Python or platform it does not support has no coverage-guided fuzzing and relies on Hypothesis.
- Run a harness with its time box, keeping crash files out of the working directory: `python fuzz/parser_fuzz.py fuzz/corpus/parser -max_total_time=60 -artifact_prefix=fuzz/artifacts/`. The CI job uses `-max_total_time=600`.
- Reproduce a crash by passing its file in place of the corpus: `python fuzz/parser_fuzz.py fuzz/artifacts/crash-<hash>`.
- Add `fuzz/artifacts/` and any folder a run grows its corpus into to `.gitignore`.

```python
import sys

import atheris

with atheris.instrument_imports():
    from mylib.parser import ParseError, parse


def test_one_input(data: bytes) -> None:
    provider = atheris.FuzzedDataProvider(data)
    try:
        parse(provider.ConsumeUnicodeNoSurrogates(4096))
    except ParseError:
        pass


atheris.Setup(sys.argv, test_one_input)
atheris.Fuzz()
```

Catch only the documented rejection (`ParseError` here); any other exception, a hang or a crash is a finding.

### Fuzz Findings Become Regression Tests

Every failure a property-based test or a fuzz run finds becomes a deterministic test before it is fixed, because a generated input that is not pinned may never be generated again.

- **P1.** Reproduce the failure from its seed or crash input.
- **P2.** Write an example-based regression test in the normal test modules using the shrunk or minimised input, and check that it fails.
- **P3.** Fix the code so the regression test and the property pass, then search the whole repository for other occurrences of the same construct, as for any bug.
- **P4.** Never make a finding go away by narrowing the generator or skipping the input, unless the input is outside the documented domain; then correct the generator and say why in the commit message.

A finding in code outside the current change is a pre-existing bug: list it in the hand-off report rather than fixing it silently. A pre-existing bug that causes the current CI failure, or stops the current change passing its build or tests (including one the change's new code merely exposes), is in scope and is fixed as part of the current work. A crash or hang on untrusted input is a security bug.

## Mutation Testing (MANDATORY)

Line coverage shows that a test ran a line, not that any test would notice the line changing. A mutation testing tool makes small changes (mutants) to the production code, such as flipping a comparison, removing a call or replacing a return value, and runs the unit tests against each one. A mutant the tests detect is killed; a mutant every test still passes against has survived, and marks behaviour no test checks. mutmut and cosmic-ray are the tools to propose; they are not pre-approved, so adding either follows the rule that third-party packages require human approval. The commands and settings below are guidance: check them against the version the repository pins.

### Scope and Time Box

- Mutate production code only, never test code, generated code, fuzz harnesses or benchmarks, and run only the unit tests against each mutant: never integration, benchmark or fuzz tests.
- On a work item, mutate only the files the branch changes against `origin/main`, using the tool's diff or incremental mode.
- Time-box every run: at most 15 minutes locally; a run still going after that is stopped. A run is a long-running command: start it in the background and wait for it to finish. A run that reaches its limit before it finishes is incomplete: report any survivors it already reported as findings, but never record its score.
- A run needs a passing unit test suite first; a failing test makes every mutant look killed, so the run is void until the tests pass.
- A repository that does not yet reference its mutation tool is not run: say so in the report and propose the tool, rather than install it.

### Surviving Mutants Are Findings

Each surviving mutant in the change is a finding, handled by P1 or P2, under the rule in P3:

- **P1.** Add a test, or strengthen an existing test's assertions, so the test fails against the mutant and passes against the original code. The test checks behaviour through the code under test, never the mutated expression's text.
- **P2.** If no input can tell the mutant from the original, the mutated code is redundant or dead: remove or simplify it rather than writing a test for it.
- **P3.** Never suppress, ignore or exclude a surviving mutant without a recorded reason: suppress a line that cannot be killed only with `# pragma: no mutate` followed by the reason (for example, an equivalent mutant that only changes logging text). An exclusion in the tool's configuration likewise carries a comment saying why the mutant cannot be killed. Repeat the reason in the commit message.

A surviving mutant in code the change did not touch, including unchanged lines of a changed file, is a pre-existing bug: list it in the hand-off report rather than fixing it.

### Running mutmut and cosmic-ray

- Use mutmut, configured in a `[tool.mutmut]` table in `pyproject.toml` and run with `mutmut run`. mutmut needs `fork`, so it does not run natively on Windows; there, or wherever mutmut cannot run the project's tests, use cosmic-ray instead.
- Set `paths_to_mutate` to the production package only and `tests_dir` to the unit tests only, so `fuzz/` harnesses, integration tests and generated code are never mutated or run.
- On a work item, mutate only the changed files: pass `mutmut run` the mutant name patterns for the modules `mcp__git__diff` with `base: main` lists (for example `mutmut run "mylib.parser.*"`). The scheduled full run passes no pattern.
- List the surviving mutants with `mutmut results` and show each one's change with `mutmut show <mutant name>`; the mutation score is the killed mutants (timeouts included) divided by the killed and survived mutants.
- Add the `mutants/` folder mutmut writes, and cosmic-ray's session database, to `.gitignore`.
- With cosmic-ray, keep its configuration in a committed TOML file, create a session with `cosmic-ray init <config> <session>`, run it with `cosmic-ray exec <config> <session>`, and report it with `cr-report <session>`. List only the changed modules as `module-path` on a work item.

```toml
[tool.mutmut]
# Sort order: alphabetical, ascending, case-insensitive
paths_to_mutate = [
    "src/mylib/",
]
# Sort order: alphabetical, ascending, case-insensitive
tests_dir = [
    "tests/unit/",
]
```

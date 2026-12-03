---
name: credfeto-python
description: Configure Python projects with isolated virtual environments, target only Python 3 (latest stable release), and write idiomatic, modular, testable Python. Use whenever a pyproject.toml, requirements.txt, setup.py, setup.cfg, or .py file is present, or Python work is being done.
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

## List Sort Order Comments (MANDATORY)

- **P1.** Every list in code has a comment immediately above it that states its sort order. This covers array and collection literals and initialisers, and lists in configuration files such as YAML, JSON with comments, project files and workflow files.
- **P2.** When adding, removing or editing an entry, keep the list in the order its comment states.
- **P3.** When a list has no sort order comment, first look for an order the list already follows: a priority or precedence field on the entries, an order the consuming code relies on (execution or evaluation order, first match wins), or an order the surrounding code or documentation defines. If one exists, add a comment naming it and keep the list in that order; do not sort it alphabetically.
- **P4.** Only when no defined order exists, add the default comment (alphabetical, ascending, case-insensitive) and sort the list to match.
- **P5.** File formats that cannot hold comments, such as plain JSON, are exempt: keep whatever order the file already has.

```python
# Sort order: alphabetical, ascending, case-insensitive
LABELS = ["bug", "Documentation", "enhancement"]
```

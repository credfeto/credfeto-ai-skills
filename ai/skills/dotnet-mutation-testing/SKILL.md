---
name: credfeto-dotnet-mutation-testing
description: Mutation test .NET code with Stryker.NET, time-boxed and scoped to the changed files, and handle surviving mutants as findings. Use whenever a .NET work item changes production code, when adding or configuring Stryker.NET, or when a mutation run reports surviving mutants.
---

# .NET Mutation Testing (MANDATORY)

Line coverage shows that a test ran a line, not that any test would notice the line changing. A mutation testing tool makes small changes (mutants) to the production code, such as flipping a comparison, removing a call or replacing a return value, and runs the unit tests against each one. A mutant the tests detect is killed; a mutant every test still passes against has survived, and marks behaviour no test checks.

## Scope and Time Box

- Mutate production code only, never test code, generated code, fuzz harnesses or benchmarks, and run only the unit tests against each mutant: never integration, benchmark or fuzz tests.
- On a work item, mutate only the files the branch changes against `origin/main`, using the tool's diff or incremental mode.
- Time-box every run: at most 15 minutes per language locally; a run still going after that is stopped. A run is a long-running command: start it in the background and wait for it to finish, one long-running command at a time. A run that reaches its limit before it finishes is incomplete: report any survivors it already reported as findings, but never record its score.
- A run needs a passing unit test suite first; a failing test makes every mutant look killed, so the run is void until the tests pass.
- A language whose repository does not yet reference its mutation tool is not run: say so in the report and propose the tool, rather than install it.

## Stryker.NET

The commands below are guidance: check them against the Stryker.NET version the repository pins. Adding the tool requires human approval, as for any third-party package; it is not pre-approved.

- Use Stryker.NET, installed as the `dotnet-stryker` local tool in `.config/dotnet-tools.json` and run as `dotnet stryker` from the solution folder. No build-dotnet MCP tool runs it. If the agent container refuses `dotnet stryker`, report the refusal verbatim and leave .NET unmeasured; never work around it with another command or a script, and never use it to run the build or the tests for any other purpose.
- Before adopting it, confirm that the pinned Stryker.NET version supports the repository's test runner, Microsoft.Testing.Platform included; if it does not, record that on the work item and do not add the tool.
- Keep its settings in a `stryker-config.json` beside the solution, not on the command line, so every run uses the same settings. List only the `<AssemblyName>.Tests` unit test projects as test projects, never Integration, Benchmark or Fuzz projects.
- Exclude generated code from mutation with negated `mutate` patterns in `stryker-config.json`: `*.g.cs`, `*.g.i.cs` and `*.Designer.cs` files, and any other generated file the report shows being mutated.
- On a work item, run only on the diff with `dotnet stryker --since:origin/main`, so only mutants in changed files are tested. The scheduled full run omits `--since`.
- Read the mutation score and the surviving mutants from the JSON or HTML report Stryker.NET writes under `StrykerOutput/`; the console summary is not a substitute when reporting survivors, because it omits their location and replacement.
- Suppress a mutant that cannot be killed only with a `// Stryker disable once <mutator> : <reason>` comment on the line, giving the reason; never disable a mutator for the whole project to hide survivors.

### Example `stryker-config.json`

JSON cannot hold comments, so the sort order is stated here: keys are in alphabetical order, `mutate` keeps the include pattern first and then the exclusions in alphabetical order, and the other arrays are in alphabetical order. Check the key names against the Stryker.NET version the repository pins.

```json
{
  "stryker-config": {
    "mutate": [
      "**/*.cs",
      "!**/*.Designer.cs",
      "!**/*.g.cs",
      "!**/*.g.i.cs"
    ],
    "project": "MyApp.Parsing.csproj",
    "reporters": [
      "html",
      "json",
      "progress"
    ],
    "solution": "MyApp.sln",
    "test-projects": [
      "MyApp.Parsing.Tests/MyApp.Parsing.Tests.csproj"
    ],
    "thresholds": {
      "break": 0,
      "high": 80,
      "low": 60
    }
  }
}
```

`break` stays at 0, because the score is gated by the mutation score ratchet, not by a fixed threshold in the tool. On a work item the diff run adds `--since:origin/main` on the command line rather than in this file, so the scheduled full run can use the same file.

## Surviving Mutants Are Findings

Each surviving mutant in the change is a finding, handled by P1 or P2, under the rule in P3:

- **P1.** Add a test, or strengthen an existing test's assertions, so the test fails against the mutant and passes against the original code. The test checks behaviour through the code under test, never the mutated expression's text, and is never an unfalsifiable test (one that passes whatever the production code does).
- **P2.** If no input can tell the mutant from the original, the mutated code is redundant or dead: remove or simplify it rather than writing a test for it.
- **P3.** Never suppress, ignore or exclude a surviving mutant without a recorded reason: an exclusion in the tool's configuration or an inline suppression carries a comment saying why the mutant cannot be killed (for example, an equivalent mutant that only changes logging text), and the commit message repeats it.

A surviving mutant in code the change did not touch, including unchanged lines of a changed file, is a pre-existing bug found during work, not a finding of the change: it is not fixed silently, because that would widen the change's scope without the human's say, and it is not dropped either. The role that finds it lists it in its hand-off report, each role that receives the list carries it unchanged, and the Orchestrator collects the lists. The Orchestrator then searches open and closed issues for the bug and presents the option to fix it to the human, so they can choose whether to bring it into the change; it makes sure an open issue tracks it if they decline. In an unattended run, it searches the issues, makes sure an open issue exists, notes it on the PR, and does not fix it.

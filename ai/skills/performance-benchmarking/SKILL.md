---
name: credfeto-performance-benchmarking
description: Design and optimise performance-critical code, and back optimisations with committed benchmarks and measured allocation thresholds. Use when writing or optimising performance-critical code, or when asked to add or update a benchmark.
---

# Performance Design and Benchmarking

## Design and Code

- Optimise for speed first, then memory (allocations).
- Prefer algorithms and data structures with better time and space complexity.
- Avoid unnecessary allocations: reuse instances, use pooling for frequently allocated objects.
- Avoid copying data unnecessarily: work in-place or pass by reference where safe.
- Avoid blocking calls on hot paths; prefer async.
- Avoid high-level abstractions (functional pipelines, heavy reflection, dynamic dispatch) on hot paths; prefer lower-level constructs.
- Use low-allocation APIs when processing strings or buffers.
- Cache expensive computed values that do not change within a given scope.
- Be mindful of implicit conversions, boxing, or type coercions on hot paths.

## Benchmark Workflow

- **P1.** **Write benchmarks alongside the code they measure**: commit them alongside that code.
  - In .NET repositories, write benchmarks as xUnit tests in the benchmark test project (`<AssemblyName>.Benchmark.Tests`), using `FunFair.Test.Common` helpers: `Benchmark<BenchmarkClass>()` to run the benchmark and `SummaryExtensions.AssertAllocationsAtMost(...)` to assert measured thresholds (zero or explicit byte threshold). Do not roll custom helpers.
  - A benchmark project is a test project, so it references the latest release of `FunFair.Test.Common`, imports the latest release of `FunFair.Test.Source.Generator` and includes `<Import Project="$(SolutionDir)UnitTests.props" Condition="Exists('$(SolutionDir)UnitTests.props')" />`, and its test fixture classes derive from `FunFair.Test.Common.TestBase` or one of its derivatives.
- **P2.** **Ensure tests and benchmarks pass before optimising**: commit them first as a standalone commit.
  - In .NET repositories, build and test before every commit with the `build` and `test` tools of the `build-dotnet` MCP server; the raw `dotnet build` and `dotnet test` commands are denied in the agent container. A role that is not granted those tools hands the build and test to a role that has them. If no `build-dotnet` tools are available in a role that is granted them, the server failed to start or connect: stop the task, comment on the issue or PR that the `build-dotnet` MCP server is not connected, and add `Blocked`; never work around it with a raw command or a script that runs one.
  - The `build` and `test` tools each start a job: wait for it with `job_result`, calling it again only while the `state` it returns is `running`, and never by polling `job_status` or using a shell wait or `sleep`.
- **P3.** **Record the baseline**: regressions against it are not acceptable.
- **P4.** **Optimise**, then compare the result against the baseline.
- **P5.** **Only commit the optimisation if it produces a measurable gain against the baseline**; otherwise discard the optimisation but keep the tests and benchmarks that were written to characterise it.

**Never run the tests of a `*.Benchmark.Tests` project (never name one as the `test` build-dotnet MCP tool's project) and never `dotnet run` one**: BenchmarkDotNet performs real measurements that take hours and spawn dozens of build processes. CI handles benchmark execution; never run benchmarks manually. Benchmarks are not functionality tests and must never be included in coverage runs.

## Environment Variables

- `FUNFAIR_TEST_BENCHMARK_BUILD_TIMEOUT_SECONDS`: overrides how long BenchmarkDotNet is allowed to spend building the isolated host project it generates for each benchmark, in `*.Benchmark.Tests` projects. Default: `600` (10 minutes).
  - Raise it when a benchmark run fails during the *build* phase (not the measurement phase) purely because the environment is slow, e.g. a virtual machine or a constrained CI runner, not to mask a genuine regression.
  - If raising this value is what makes a build/test run pass, comment on the PR stating the value that was required, so the default can be reconsidered for that environment.

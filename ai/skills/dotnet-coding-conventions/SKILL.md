---
name: credfeto-dotnet-coding-conventions
description: Follow .NET identifier naming conventions, prefer StringComparer over string.Equals with a StringComparison, keep one type per file matching the file name, use positional records or readonly record structs instead of hand-written data classes, prefer struct/record struct for small immutable values, add DebuggerDisplay attributes, prefer ValueTask and propagate CancellationToken through async code, use System.TimeProvider instead of obsolete time-source abstractions, obtain HttpClient only through IHttpClientFactory, never modify nuget.config, and look up packages through the configured NuGet sources before searching for or adding one. Use whenever writing or reviewing .NET production code.
---

# .NET Coding Conventions

## Configuration (MANDATORY)

- Never modify `nuget.config`; it is managed by the repo owner, not by AI.
- Before searching for or adding a package, check which sources are actually configured: `dotnet nuget list source`. Use those sources for lookups rather than assuming nuget.org, since they may include a private feed, proxy, or mirror.
- Look up a package's available versions with the `package_versions` tool of the `build-dotnet` MCP server, which queries the configured sources. This applies to MSBuild SDK packages in `global.json` too. Ask for pre-release versions (the tool's pre-release option) only when the task explicitly needs a pre-release, because release versions are the default choice.
- The raw `dotnet package search` command is denied in the agent container. If no `build-dotnet` tools are available in a role that is granted them, the server failed to start or connect: stop the task, comment on the issue or PR that the `build-dotnet` MCP server is not connected, naming the instruction that requires the stop, as a link to its section, and add `Blocked` (first search the knowledge base for a recorded fix, list every search made in that comment, and use `Blocked` only when no recorded fix applies). Never work around it with a raw command or a script that runs one. On a PR, when the diagnosis is an environment or infrastructure problem (such as a bug in the container image, a missing tool or a transient infrastructure issue) rather than a bug in the PR's own code, end that comment with the trailer line `<!-- orchestrator:env-block image-sha=${IMAGE_SHA_DEVELOPMENT_AGENT} -->`, replacing the variable with its value from your own container environment, so `Blocked` can be cleared automatically once a fixed image ships; use the marker for no other kind of block.
- Never fetch nuget.org URLs (`curl`, `WebFetch` or any HTTP call to `api.nuget.org`) and never pass `--source` pointing at nuget.org, because that skips the configured feeds: packages that exist only on the private feed look missing, and the versions shown may not be the ones restore can use.

## HTTP Clients (MANDATORY)

- Production code obtains `HttpClient` only through `IHttpClientFactory`: register a typed or named client with `AddHttpClient` and attach retry and resilience behaviour as policies on that registration. Never write `new HttpClient(...)` or keep a static or shared `HttpClient` instance, because the factory pools and recycles handlers (avoiding socket exhaustion and stale DNS), configures handlers in one place, and adds request logging and policies to every client it creates.
- Tests may construct an `HttpClient` around a fake `HttpMessageHandler` and return it from a mocked `IHttpClientFactory`.

## Naming Conventions

| Identifier | Convention | Example |
| ---------- | ---------- | ------- |
| Private constants (`const`) | `UPPER_SNAKE_CASE` | `private const int MAX_RETRY_COUNT = 3;` |
| Enum members | `UPPER_SNAKE_CASE` | `NO_REFERRER_WHEN_DOWNGRADE` |
| Private instance fields | `_camelCase` | `private readonly string _emailAddress;` |
| Private static readonly fields | `PascalCase` | `private static readonly Regex HostRegex = ...;` |
| Public/internal constants (`const`) | `PascalCase` | `public const int MaximumStringLength = 255;` |
| Public/internal properties | `PascalCase` | `public int PageSize { get; }` |
| Public/internal methods | `PascalCase` | `public bool TryParse(...)` |
| Local variables | `camelCase` | `int retryCount = 0;` |
| Method parameters | `camelCase` | `void Method(int retryCount, ...)` |
| Interfaces | `IPascalCase` | `IHostedBackgroundService` |
| Type parameters (generics) | `TPascalCase` | `<TKey, TValue>` |

## String Comparison

- Prefer `StringComparer.<type>.Equals(x, y)` over `string.Equals(x, y, StringComparison.<type>)`, enforced by FFS0050 (from the org-owned `FunFair.CodeAnalysis` package).
- This applies to all `StringComparison` variants (`Ordinal`, `OrdinalIgnoreCase`, etc.).
- Do not use `StringComparison.InvariantCulture`, `StringComparison.InvariantCultureIgnoreCase`, `StringComparison.CurrentCulture`, or `StringComparison.CurrentCultureIgnoreCase`, enforced by FFS0045 to FFS0048.

## Source File Organisation

- One type per file: class, record, struct, interface, or enum.
- File name must match the type name exactly (e.g. `FooBar.cs` for `class FooBar`).
- Every collection literal or initialiser has a comment immediately above it stating its sort order; MSBuild project files are exempt, because their item lists are kept ordered by the repository's project-file tooling. Keep the list in that order; where there is no comment, look first for an order the list already follows (a priority field, an order the consuming code relies on, or one the surrounding code or documentation defines) and name it, and only when none exists add the default comment (alphabetical, ascending, case-insensitive) and sort to match. Formats that cannot hold comments keep whatever order the file already has.

## Constructor-Bypassing Instantiation (MANDATORY)

Never obtain an instance of a type by skipping its constructor (`RuntimeHelpers.GetUninitializedObject` or `FormatterServices.GetUninitializedObject`), in production code or tests, even when you cannot construct or mock it. The object skips its invariants and initialisation, so tests pass against an object that cannot exist in production and the real problem stays hidden.

- **P1.** Look first for a real way to build the type: a public constructor or factory, a builder, or an existing fixture or test helper.
- **P2.** Also check the org test libraries (`FunFair.Test.Common` and `FunFair.Test.Infrastructure`).
- **P3.** If none exists, stop and ask the human how to get a real instance, posting the question on the issue or PR and adding `Blocked`, naming this rule as a link to its section. In an interactive session, ask in chat first and mirror the answer as a comment.
- **P4.** Do not carry on, or write a workaround, until the human has answered, because a workaround written in the meantime is the shortcut this rule forbids.

## Data Types: Prefer Records over Classes

Use a positional `record` (or `readonly record struct`) instead of a hand-written data class wherever the type is a pure carrier of data with no behaviour.

```csharp
// WRONG: hand-written data class
public sealed class GlobalJsonInfo
{
    public GlobalJsonInfo(string? sdkVersion, string? rollForward, bool? allowPrerelease)
    {
        this.SdkVersion = sdkVersion;
        this.RollForward = rollForward;
        this.AllowPrerelease = allowPrerelease;
    }

    public string? SdkVersion { get; }
    public string? RollForward { get; }
    public bool? AllowPrerelease { get; }
}

// CORRECT: positional record
[DebuggerDisplay("SdkVersion={SdkVersion}, RollForward={RollForward}, AllowPrerelease={AllowPrerelease}")]
public sealed record GlobalJsonInfo(string? SdkVersion, string? RollForward, bool? AllowPrerelease);
```

- Always add `[DebuggerDisplay("...")]` showing all key properties (see Debugger Diagnostics below).
- If the type is a pure value (no identity semantics, small, immutable) prefer `readonly record struct` over `record class`.
- If the target framework does **not** support records (e.g. `netstandard2.0`), continue using a `class` or `struct`, but manually implement everything a record would provide: a constructor that sets all properties, read-only auto-properties, `Equals`, `GetHashCode`, `ToString`, and `IEquatable<T>`.

## Asynchronous Code and Cancellation

- Prefer async over sync wherever supported; never block on async operations (always await or use async continuations); propagate async through the call stack, with no synchronous wrappers around async operations.
- Prefer `ValueTask`/`ValueTask<T>` over `Task`/`Task<T>`: avoids heap allocations on synchronous-completion paths. Only use `Task`/`Task<T>` where `ValueTask` is unsupported or the method always completes asynchronously.
- All async methods must accept and pass down a `CancellationToken`; prefer overloads that accept one.
- Never create a new `CancellationToken` when one has been provided, unless combining with a timeout via `CancellationTokenSource.CreateLinkedTokenSource`.
- Do not pass `CancellationToken.None` without an explicit documented reason.

## Value Types (struct / record struct)

- Prefer `struct` or `record struct` over `class` for small, short-lived, immutable data; avoids heap allocations.
- Use `struct` when the type is logically a value (not an identity), is generally small, and is frequently created/discarded.
- Prefer `readonly struct` or `readonly record struct` to enforce immutability and enable compiler optimisations.
- Avoid mutable structs; unexpected copy semantics cause subtle bugs.
- Do not use `struct` for types that need inheritance or will be boxed frequently.

## Debugger Diagnostics

- All value types (`struct`, `record struct`, records with positional parameters) must have `[DebuggerDisplay("...")]` showing key fields.
- All configuration/options classes must have `[DebuggerDisplay("...")]` showing key properties.

## Time Abstraction

- Use `System.TimeProvider` (.NET 8+) for all time abstractions.
- Never use `Credfeto.Date.ICurrentTimeSource` or `FunFair.Common.Services.IDateTimeSource`; these are obsolete.
- In tests, always obtain a time provider from `MockDateTimeSources` (`Past`, `Future`, `AdvancingDateTimeUseWithCaution`); each returns a `FakeTimeProvider`, so call `Advance()`/`SetUtcNow()` on it to move the clock. Never construct `FakeTimeProvider` directly and never roll a custom mock.
- Do not add an explicit `Microsoft.Extensions.TimeProvider.Testing` PackageReference to test projects; it arrives transitively via `FunFair.Test.Infrastructure`.

### Test Date Values (MANDATORY)

Never use hardcoded literal dates (e.g. `new DateTime(2024, 1, 1)`) in tests. Use the `MockDateTimeSources` helpers instead:

| Scenario | Use |
| -------- | --- |
| A date in the past | `MockDateTimeSources.Past` |
| A date in the future | `MockDateTimeSources.Future` |
| A date that advances over time (use sparingly) | `MockDateTimeSources.AdvancingDateTimeUseWithCaution` |

- `MockDateTimeSources.AdvancingDateTimeUseWithCaution` auto-advances the clock by one day on each read (not wall-clock time); only use it when the test genuinely requires time to move on its own. Prefer `Past` or `Future` for all other cases.

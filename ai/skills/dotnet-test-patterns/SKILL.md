---
name: credfeto-dotnet-test-patterns
description: Write .NET unit tests using FunFair.Test.Common/FunFair.Test.Infrastructure base classes, mocking helpers, date sources, and xunit assertion patterns instead of hand-rolled equivalents. Use whenever writing or reviewing a .NET unit test (a *.Tests project).
---

# .NET Unit Test Patterns

## Test Fixture Base Classes

Test fixture classes must derive from `FunFair.Test.Common.TestBase` or one of its derivatives:

| Test type | Base class |
| --------- | ---------- |
| General unit tests | `TestBase` |
| Dependency injection registration tests | `DependencyInjectionTestsBase` |
| Validator tests | `ComplexValidatorTestBase` |
| Simple validator tests | `ValidatorTestBase` |
| Comparable object type tests | `ComparableObjectTestBase` |
| Comparable value type tests | `ComparableValueTestBase` |
| Equatable object type tests | `EquatableObjectTestBase` |
| Equatable value type tests | `EquatableValueTestBase` |
| Integration tests | `IntegrationTestBase` |
| General unit tests where we want logging | `LoggingTestBase` |
| Value type JSON converters | `JsonConverterStructTestBase` |
| Object type JSON converters | `JsonConverterTestBase` |
| Unit tests where we want to write temp files to disk and have them cleaned up | `LoggingFolderCleanupTestBase` |
| Tests on model binders | `ModelBinderTestsBase` |

All test projects must:

- Reference the latest release of `FunFair.Test.Common`.
- Import the latest release of `FunFair.Test.Source.Generator`.
- Include `<Import Project="$(SolutionDir)UnitTests.props" Condition="Exists('$(SolutionDir)UnitTests.props')" />`.

### Setting Up a Test Support Library (MANDATORY)

When a project is a test support library (provides mocks, helpers, or base types for test projects, e.g. `*.Tests.Mocks`, `*.Tests.Common`) but is **not** itself a test runner, it must have all four of the following properties set explicitly:

```xml
<IsTestProject>false</IsTestProject>
<IsTestingPlatformApplication>false</IsTestingPlatformApplication>
<UseMicrosoftTestingPlatformRunner>true</UseMicrosoftTestingPlatformRunner>
<TestingPlatformDotnetTestSupport>true</TestingPlatformDotnetTestSupport>
```

It must also import `UnitTests.props` (a temporary workaround required by the build-check tooling; drop it once the tooling no longer requires the import):

```xml
<Import Project="$(SolutionDir)UnitTests.props" Condition="Exists('$(SolutionDir)UnitTests.props')" />
```

- `IsTestProject=false`: tells the build-check tooling this is not a test project; without it, a project referencing test packages that lacks this flag is expected to be a test runner and buildcheck errors.
- `IsTestingPlatformApplication=false`: overrides the implicit `true` set by `FunFair.Test.Common`, xunit, and similar packages; without it, `dotnet test` on .NET 10 attempts to run the project as an executable and fails because `OutputType=Library`.
- `UseMicrosoftTestingPlatformRunner=true`: required by the build-check tooling for any project that references test packages, even when `IsTestProject=false`.
- `TestingPlatformDotnetTestSupport=true`: required for any project that references test packages (e.g. `xunit.v3.extensibility.core`, `FunFair.Test.Common`), even when `IsTestProject=false`; without it, buildcheck reports `Should specify TestingPlatformDotnetTestSupport as true`.

These projects keep `OutputType=Library`. Never target them for test runs; see [Identifying Test Projects](#identifying-test-projects-mandatory) below.

### Identifying Test Projects (MANDATORY)

A project is a test project **only** if its assembly name ends with one of these suffixes:

| Suffix | Type |
| ------ | ---- |
| `.Tests` | Unit tests |
| `.Integration.Tests` | Integration tests |
| `.Benchmark.Tests` | Benchmarks |

- **Never** use "contains 'Test'" in a project name as a heuristic; a project named `*.TestHarness`, `*.Tests.Mocks`, or `*.Tests.Common` is NOT a test project.
- **Never** run the tests of a `*.Benchmark.Tests` project (never name one as the `test` tool's project) and never `dotnet run` one; BenchmarkDotNet performs real measurements that take hours and spawn dozens of build processes. CI handles benchmarks; never run them manually.
- **Never** name a project as a test target if its csproj contains `<IsTestProject>false</IsTestProject>` or `<IsTestingPlatformApplication>false</IsTestingPlatformApplication>`.
- **Do not** rely on `OutputType` or the project SDK as a discriminator; with Microsoft.Testing.Platform, legitimate test projects also use `OutputType=Exe`, and some test projects use `Microsoft.NET.Sdk.Web`.
- **Always** verify `IsTestingPlatformApplication` in the csproj: this is the property `dotnet test` in .NET 10 uses for discovery, not `IsTestProject`. The naming convention and `IsTestingPlatformApplication` are the only reliable signals.

### Test Assembly Naming

| Test type | Assembly name pattern |
| --------- | --------------------- |
| Unit tests | `<AssemblyName>.Tests` |
| Integration tests | `<AssemblyName>.Integration.Tests` |
| Benchmarks | `<AssemblyName>.Benchmark.Tests` |

### Source Generator Test Projects

When writing unit tests that directly reference a source generator project via `<ProjectReference>` on .NET 10+, add the following MSBuild target to the test project's `.csproj`:

```xml
<Target Name="RemoveGeneratorNuGetCompileDependencies"
        AfterTargets="ResolveProjectReferences"
        BeforeTargets="ResolveAssemblyReferences">
  <ItemGroup>
    <_ResolvedProjectReferencePaths Remove="@(_ResolvedProjectReferencePaths)"
        Condition="'%(_ResolvedProjectReferencePaths.NuGetPackageId)' != '' And '%(_ResolvedProjectReferencePaths.IncludeRuntimeDependency)' == 'false'" />
  </ItemGroup>
</Target>
```

This prevents the generator's Roslyn NuGet dependencies (e.g. `System.Collections.Immutable 9.0` exported via `GetDependencyTargetPaths`) from appearing alongside the .NET 10 in-box versions in the test project's reference list, which would cause CS1685 ("predefined type defined in multiple assemblies").

## NSubstitute and FunFair.Test.Common Patterns

| Instead of | Use |
| ---------- | --- |
| `Substitute.For<IMyInterface>()` | `GetSubstitute<IMyInterface>()` (static, no `this.`) |
| `Substitute.For<ILogger<MyClass>>()` | `this.GetTypedLogger<MyClass>()` (instance, requires `this.`) |

- Never call `Substitute.For<T>()` in classes deriving from `TestBase` or `DependencyInjectionTestsBase`.
- Remove unused `using NSubstitute;` after replacing all `Substitute.For<>()` calls.
- All instance method calls on `TestBase` (including `GetTypedLogger<T>()`, `GetSubstitute<T>()`, `CancellationToken()`, and custom helpers) require explicit `this.`; IDE0009 is enforced as an error. Static helpers (e.g. `GetSubstitute<T>()`) must remain `static` to avoid this requirement.

## DI Setup Test Patterns

Use `AddMockedService<T>()` in tests deriving from `DependencyInjectionTestsBase` instead of concrete inner classes or `Substitute.For<T>()`:

```csharp
// Correct
private static IServiceCollection Configure(IServiceCollection services)
{
    return services.AddMyModule()
                   .AddMockedService<IFoo>()
                   .AddMockedService<IBar>();
}
```

Registering mocked `IOptions<T>`:

```csharp
// Correct
.AddMockedService<IOptions<MyOptions>>(static o => o.Value.Returns(new MyOptions()))

// Wrong
.AddSingleton<IOptions<MyOptions>>(Options.Create(new MyOptions()))
```

- Never create concrete no-op inner classes to satisfy DI mocking.
- `GetSubstitute<T>()` is safe in `static` Configure methods.

## FunFair.Test.*: Prefer Library Code Over Custom Implementations (MANDATORY)

**Do not write code that FunFair.Test.* already provides.** Before implementing a custom test helper, check what `FunFair.Test.Common` and `FunFair.Test.Infrastructure` offer.

### FunFair.Test.Infrastructure

`FunFair.Test.Infrastructure` is already a transitive dependency of `FunFair.Test.Common`; no explicit `<PackageReference>` is needed.

**`MockBase<T>`** (`FunFair.Test.Infrastructure.Mocks`): as of `FunFair.Test.Common` 6.3.1.2342, `MockBase<T>` moved from `FunFair.Test.Common.Mocks` to `FunFair.Test.Infrastructure.Mocks`. When upgrading to 6.3.1.2342 or later, update the `using` directive in any file that references `MockBase<T>`:

```csharp
// BEFORE (FunFair.Test.Common < 6.3.1.2342)
using FunFair.Test.Common.Mocks;

// AFTER (FunFair.Test.Common >= 6.3.1.2342)
using FunFair.Test.Infrastructure.Mocks;
```

**`HttpClientFactoryExtensions`** (`FunFair.Test.Infrastructure.Extensions`): use `MockCreateClientWithResponse` to set up a named `IHttpClientFactory` substitute with a fixed response; do NOT hand-write `GetSubstitute<IHttpClientFactory>()` + `.Returns()` for simple cases:

```csharp
IHttpClientFactory factory = GetSubstitute<IHttpClientFactory>();
factory.MockCreateClientWithResponse(
    clientName: "MyClientName",
    httpStatusCode: HttpStatusCode.OK,
    responseMessage: """{"data":[]}"""
);
```

Overloads accept `string`, typed object (serialised to JSON), or `HttpStatusCode`-only. Use the typed overload when the response is a .NET object to avoid manual serialisation.

**Limitation**: `MockCreateClientWithResponse` sets up one fixed response per named client. For tests that need sequential different responses from the same client, use `NSubstitute`'s `.Returns()` with a delegate or a custom `HttpMessageHandler`.

Production code obtains `HttpClient` only through `IHttpClientFactory`. Tests may construct an `HttpClient` around a fake `HttpMessageHandler` and return it from a mocked `IHttpClientFactory`; `MockCreateClientWithResponse` above covers the simple case.

### Patterns not to reinvent

- Custom `ILogger<T>` mocks → `this.GetTypedLogger<T>()`
- Custom `TimeProvider` fakes → `MockDateTimeSources` (`Past`, `Future`, `AdvancingDateTimeUseWithCaution`) from `FunFair.Test.Infrastructure`
- Custom `IHttpClientFactory` setups → `MockCreateClientWithResponse`

## Types You Cannot Construct or Mock (MANDATORY)

Never use `RuntimeHelpers.GetUninitializedObject` or `FormatterServices.GetUninitializedObject` to get an instance of a type you cannot construct or mock; skipping the constructor skips the type's invariants and initialisation, so tests pass against an object that cannot exist in production.

1. Look first for a real way to build the type: a public constructor or factory, a builder, or an existing fixture or test helper.
2. Check the org test libraries (`FunFair.Test.Common` and `FunFair.Test.Infrastructure`).
3. If none exists, stop and ask the human how to get a real instance. Post the question and add `Blocked`. In an interactive session, ask in chat and mirror the answer as a comment.
4. Do not carry on, or write a workaround, until the human has answered, because a workaround written in the meantime is the constructor-bypassing shortcut this rule forbids.

## xunit Assertion Patterns

`Assert.Single(collection)` returns the single element: capture it directly instead of asserting then indexing:

```csharp
// WRONG
Assert.Single(collection);
var item = collection[0];

// CORRECT
var item = Assert.Single(collection);
```

`Assert.NotNull(result)` returns the checked element; capture it with `AssertReallyNotNull` if it is going to be used later in the test body:

```csharp
// WRONG (object)
Assert.NotNull(result);
Assert.Equals("Hello World", result.Name);

// CORRECT
var itemResult = AssertReallyNotNull(result);
Assert.Equals("Hello World", itemResult.Name);

// WRONG (value type)
Assert.NotNull(result);
Assert.Equals("Hello World", result.Value!.Name);

// CORRECT
var itemResult = AssertReallyNotNull(result);
Assert.Equals("Hello World", itemResult.Name);
```

## Test Date Values (MANDATORY)

Never use hardcoded literal dates (e.g. `new DateTime(2024, 1, 1)`) in tests. Use the `MockDateTimeSources` helpers instead:

| Scenario | Use |
| -------- | --- |
| A date in the past | `MockDateTimeSources.Past` |
| A date in the future | `MockDateTimeSources.Future` |
| A date that advances over time (use sparingly) | `MockDateTimeSources.AdvancingDateTimeUseWithCaution` |

`MockDateTimeSources.AdvancingDateTimeUseWithCaution` auto-advances the clock by one day on each read (not wall-clock time); only use it when the test genuinely requires time to move on its own. Prefer `Past` or `Future` for all other cases.

- In tests, always obtain a time provider from `MockDateTimeSources` (`Past`, `Future`, `AdvancingDateTimeUseWithCaution`); each returns a `FakeTimeProvider`, so call `Advance()`/`SetUtcNow()` on it to move the clock. Never construct `FakeTimeProvider` directly and never roll a custom mock.
- Do not add an explicit `Microsoft.Extensions.TimeProvider.Testing` PackageReference to test projects; it arrives transitively via `FunFair.Test.Infrastructure`.

## Unfalsifiable Tests

An unfalsifiable test passes whatever the production code does. Ask of every test: "What change to the production code would make this test fail?" If the answer is none, or only a change the compiler would already reject, remove the test or rewrite it to exercise behaviour through the code under test.

### Interface Members by Reflection

```csharp
// WRONG: a missing or renamed member is already a compile error, and nameof would not even compile without it
[Fact]
public void InterfaceHasTryParseMethod()
{
    MethodInfo? method = typeof(IAccountAddressParser).GetMethod(nameof(IAccountAddressParser.TryParse));

    Assert.NotNull(method);
}
```

```csharp
// CORRECT: fails if the implementation accepts an address it should reject
[Fact]
public void TryParseRejectsAddressWithoutPrefix()
{
    IAccountAddressParser parser = new AccountAddressParser();

    bool parsed = parser.TryParse(value: "1234567890abcdef1234567890abcdef12345678", out AccountAddress? address);

    Assert.False(parsed, userMessage: "Address without 0x prefix should be rejected");
    Assert.Null(address);
}
```

### Constructor Stores Its Arguments

```csharp
// WRONG: Customer is a positional record, so the compiler generates the assignment the test checks
[Fact]
public void ConstructorStoresName()
{
    Customer customer = new(Name: "Alice", Email: "alice@example.com");

    Assert.Equal(expected: "Alice", actual: customer.Name);
}
```

```csharp
// CORRECT: when the constructor has logic, such as normalisation, test that logic; when it has none, write no test for it
[Fact]
public void ConstructorNormalisesToLowerCase()
{
    EmailAddress email = new(value: "Alice@Example.com");

    Assert.Equal(expected: "alice@example.com", actual: email.Value);
}
```

### Mock Returns the Configured Value

```csharp
// WRONG: no production code runs; the test checks NSubstitute, not the application
[Fact]
public void TimeSourceReturnsConfiguredTime()
{
    ICurrentTimeSource timeSource = GetSubstitute<ICurrentTimeSource>();
    timeSource.UtcNow()
              .Returns(IssuedAt);

    Assert.Equal(expected: IssuedAt, actual: timeSource.UtcNow());
}
```

```csharp
// CORRECT: the mock feeds the code under test, and the test checks what that code does with the value
[Fact]
public void TokenIsExpiredAfterItsLifetime()
{
    ICurrentTimeSource timeSource = GetSubstitute<ICurrentTimeSource>();
    timeSource.UtcNow()
              .Returns(IssuedAt.AddMinutes(16));
    TokenValidator validator = new(timeSource: timeSource, lifetime: TimeSpan.FromMinutes(15));

    Assert.True(validator.IsExpired(issuedAt: IssuedAt), userMessage: "Token older than its lifetime should be expired");
}
```

### Tautologies and Guaranteed Values

```csharp
// WRONG: a constant compared with itself, and the expected value re-derived with the code under test
Assert.Equal(expected: Limits.MaximumPageSize, actual: Limits.MaximumPageSize);
Assert.Equal(expected: PriceCalculator.Total(order), actual: PriceCalculator.Total(order));

// WRONG: new never returns null, and the non-nullable type already says so
Assert.NotNull(new OrderBuilder());
```

```csharp
// CORRECT: the expected value is worked out independently of the code under test
Assert.Equal(expected: 23.50m, actual: PriceCalculator.Total(OrderWithItemsPriced(10.00m, 13.50m)));
```

### Legitimate Exceptions

These can fail for a change the compiler accepts, so they are not unfalsifiable:

- DI registration tests deriving from `DependencyInjectionTestsBase` (see DI Setup Test Patterns above): a missing or wrong registration is a runtime failure, not a compile error.
- Tests of source generators and analyzers, whose output or diagnostics the compiler does not check against intent.
- Public API snapshot tests that pin a library's published surface.
- Contract or serialisation tests that pin a wire format:

```csharp
// LEGITIMATE: renaming the property, or changing its JsonPropertyName, compiles but breaks every client
[Fact]
public void SerialisesAccountIdWithWireName()
{
    string json = JsonSerializer.Serialize(value: new AccountDto(AccountId: 42), jsonTypeInfo: AppJsonContext.Default.AccountDto);

    Assert.Equal(expected: "{\"accountId\":42}", actual: json);
}
```

## Mock Setup Helpers

When a mock setup expression (NSubstitute, Moq, or equivalent) is used in more than one test, extract it into a dedicated `private static` method named `Mock<InterfaceName><MethodName>`, for example, `MockBranchClassificationIsPullRequest`. The helper accepts the mock instance and any variable arguments, and returns the configured mock (or `void` if chaining is not needed). Do not inline the same setup expression across multiple tests.

## Parameterised Tests

Prefer parameterised tests over duplicated test methods: each behavioural variant is a data point, not a separate method. Use xUnit `[Theory]`/`[InlineData]`.

## Test Scope and Warnings

- Write unit tests before every commit; every new behaviour must have corresponding tests.
- Test projects are not exempt from the warning-suppression rules: never use `#pragma warning disable <ID>`, `<NoWarn>`, `<WarningsNotAsErrors>` or `[SuppressMessage]` in test code without explicit written permission from the repo owner.
- Do not widen a type or member's visibility (`private` to `internal`, `internal` to `public`) solely to make a null-argument path testable. If the only reason to reach a member from a test is to pass `null` (typically via the null-forgiving operator `!`) against a non-nullable parameter, that call is not a real scenario any compiler-checked caller can produce, so there is nothing to test.

## Test Quality

- Tests must meet the same code quality standards as production code.
- Test behaviour, not implementation: refactoring production code must not unnecessarily break tests.
- Use constants, builders, or factory helpers rather than hardcoded values likely to change.

## Compile-Time Configuration

Cover compile-time configuration (environment constants, build-time feature flags) with unit tests, not runtime assertions, which pollute production code.

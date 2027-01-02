---
name: credfeto-dotnet-nullable-and-warnings
description: Treat nullable reference type annotations as a compiler-enforced contract with no defensive null guards on non-nullable parameters, build every project with warnings as errors, and never suppress a warning without explicit written permission from the repo owner; fix NuGet restore dependency errors (NU1603, NU1605) and vulnerability warnings (NU1901 to NU1904) by updating the dependency chain. Use whenever writing or reviewing .NET code that touches nullability, adds a null check, or encounters a build warning or NuGet restore dependency error.
---

# .NET Nullable Reference Types and Warning Suppression

## Nullable Reference Types (MANDATORY)

`<Nullable>enable</Nullable>` is a project-wide requirement for all .NET code, and warnings are errors (see Warning Suppression below). Every caller of every member, public or otherwise, is therefore itself built under `#nullable enable`: a caller passing null into a non-nullable parameter is a compiler-reported bug at the call site, not a runtime condition the callee needs to defend against.

- Do not add `ArgumentNullException.ThrowIfNull(...)` or hand-written null guards for parameters typed as non-nullable reference types, on any member, public, internal, or private. Reaching that check at runtime means the compiler-enforced contract was already violated; fix the call site, do not add a defensive check for it.
- This does not relax input validation for untrusted external input (deserialised request bodies, query strings, file contents, env vars, message queue payloads): deserialisers, reflection, and non-nullable-aware callers outside the codebase can all still produce a runtime null despite a non-nullable annotation, so those boundaries keep validating in full.
- If a parameter's nullability is genuinely uncertain at the call site (deserialisation, an external API contract, a third-party library without nullable annotations), type it `T?` and handle the null explicitly, rather than declaring it non-nullable and adding a guard to compensate.
- Do not widen a type or member's visibility (`private`→`internal`, `internal`→`public`) solely to make a null-argument path testable. If the only reason to reach a member from a test is to pass `null` (typically via the null-forgiving operator `!`) against a non-nullable parameter, that call is not a real scenario any compiler-checked caller can produce, so there is nothing to test; removing the guard per this rule also removes the coverage obligation for that path.

## Warning Suppression and Errors

- Every project must build with `<TreatWarningsAsErrors>true</TreatWarningsAsErrors>`.
- Never use `#pragma warning disable <ID>`, `<NoWarn>`, `<WarningsNotAsErrors>`, or `[SuppressMessage]` without **explicit written permission from the repo owner**. Exceptions: per-advisory NuGet audit suppressions and pre-approved conflicting-diagnostic resolutions.
- If a warning fires, fix the root cause. If the fix is non-obvious, raise a GitHub issue rather than suppressing the warning.
- Test projects are **not** exempt from this rule; suppressing warnings in test code is equally prohibited without explicit permission.
- **Exception: conflicting diagnostics.** When fixing one diagnostic raises another, follow the dotnet-analyzer-conflicts skill. Its resolution table is a global, pre-approved route recorded once for every repo, where the local-file exception below is a per-repo route approved by a PR comment. What a table entry permits, and what to do for a pair not in the table, is set out in that skill.
- **Exception: project-specific local instruction files.** A project's own local AI instructions may explicitly document approved suppressions for that repository. Approval must be granted via a PR comment from the repo owner; the local instruction file alone is not sufficient to grant permission. When a repo owner approves a suppression via a PR comment, the local instruction file must be updated in that same PR to document: the specific warning ID, the affected class of code, and the reasoning for the exception. Once documented following an explicit PR comment approval, that entry satisfies the "explicit written permission from the repo owner" requirement for future suppressions of that warning ID in that class of code. Local instructions take precedence over this rule where they exist.

## NuGet Restore Dependency Errors (MANDATORY)

Restore errors `NU1603` and `NU1605` are dependency problems in the repository, not package-feed or infrastructure failures: fix them in your own PR and never add `Blocked` for them. Search the knowledge base for the error code before attempting the fix, and add or update the note once it is fixed, because fixes for them are recorded there.

- `NU1603` (`<Pkg> X depends on <Dep> (>= A) but <Dep> A was not found ... B was resolved instead`) and `NU1901` to `NU1904` (`Package <Dep> X has a known <severity> severity vulnerability`): a package version missing from the feed, or a vulnerable transitive version, means the dependency chain needs updating to its latest versions, not pinning at the old one, because the latest releases depend on versions the feed has and carry the security fixes:
  - Find the direct `PackageReference` that pulls the chain in, because `<Pkg>` or `<Dep>` may itself be transitive. Update that direct reference to its latest version first, then restore again.
  - Only if that does not clear the error or warning, add a direct `PackageReference` to `<Dep>`. For `NU1603`, use its latest version, never below the resolved version B, because an older pin only brings the error back. For `NU1901` to `NU1904`, use a patched version and add it only to the project that reports the warning, because a pin anywhere else forces the version on projects that do not need it.
  - Never add a `NuGetAuditSuppress` in place of these steps, because a suppression hides a vulnerability that an update fixes.
  - When the version chosen would be a pre-release and a stable release later in SemVer order exists, use the latest such stable release; otherwise use the latest version, pre-release included. Never move to a stable release below the version already referenced or, for the `NU1603` `<Dep>` pin, below the resolved version B, because that is a downgrade that brings the error back.
  - Comment on the PR naming the missing package version (`<Dep> A`) for `NU1603`, or the vulnerable package version and its advisory for `NU1901` to `NU1904`, and the update made, so a reviewer can see why a package changed.
- `NU1605` (`Detected package downgrade: <Dep> from <newer> to <older>`): a direct reference to `<Dep>` is lower than the version a dependency now needs. Raise the direct reference to `<newer>`. A direct reference to a package that is also a transitive dependency (such as `System.Security.Cryptography.Pkcs`) is usually a security pin over a vulnerable transitive version: raise it, never remove it, because removing it brings the vulnerable version back.
- After the fix, run the `restore` and `build` tools of the `build-dotnet` MCP server again and confirm the error or warning is gone and no new `NU1901` to `NU1904` warning appears. Each of those tools starts a job: wait for it with `job_result`, calling it again only while the `state` it returns is `running`, and never by polling `job_status` or using a shell wait or `sleep`.

### Package Lookups and Build Tools (MANDATORY)

- Never modify `nuget.config`; it is managed by the repo owner, not by AI.
- Before searching for or adding a package, check which sources are actually configured (`dotnet nuget list source`) and use those rather than assuming nuget.org, since they may include a private feed, proxy, or mirror.
- Look up a package's available versions with the `package_versions` tool of the `build-dotnet` MCP server, which queries the configured sources. This applies to MSBuild SDK packages in `global.json` too. Ask for pre-release versions only when the task explicitly needs a pre-release, because release versions are the default choice.
- Never fetch nuget.org URLs (`curl`, `WebFetch` or any HTTP call to `api.nuget.org`) and never pass `--source` pointing at nuget.org, because that skips the configured feeds.
- The raw `dotnet package search`, `dotnet restore` and `dotnet build` commands are denied in the agent container. A role that is not granted the `build-dotnet` tools hands the build to a role that has them. If no `build-dotnet` tools are available in a role that is granted them, the server failed to start or connect: stop the task, comment on the issue or PR that the `build-dotnet` MCP server is not connected, and add `Blocked`. Never work around it with a raw command or a script that runs one.

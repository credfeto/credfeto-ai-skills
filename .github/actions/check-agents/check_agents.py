"""Fail if agent definitions disagree with ai/agents/config.yaml.

Checks that every skill config.yaml preloads exists in ai/skills, that every
agent config.yaml lists has an AGENT.md, that every AGENT.md frontmatter
has exactly the documented keys with the values config.yaml requires, that
every "@<group>" tool reference names a tool group config.yaml defines, and
that no mechanical role is granted the Skill tool.
"""

import os
import pathlib
import re
import sys

import yaml

AGENTS_DIR = pathlib.Path("ai/agents")
SKILLS_DIR = pathlib.Path("ai/skills")
SKILL_PREFIX = "credfeto-"
ALLOWED_KEYS = {"name", "description", "model", "tools", "skills"}
TOOL_GROUPS_KEY = "tool_groups"
GROUP_PREFIX = "@"
# Sort order: alphabetical, ascending, case-insensitive
NON_AGENT_KEYS = {"default", TOOL_GROUPS_KEY}
MECHANICAL_ROLES = (
    "changelog",
    "ci-monitor",
    "code-tester",
    "committer",
    "pr-submitter",
)
FRONTMATTER = re.compile(r"\A---[ \t]*\n(.*?)\n---[ \t]*(?:\n|\Z)", re.DOTALL)


def read_frontmatter(path):
    """Return the parsed YAML frontmatter of a file, or None if absent."""
    match = FRONTMATTER.match(path.read_text(encoding="utf8"))
    if match is None:
        return None
    parsed = yaml.safe_load(match.group(1))
    return parsed if isinstance(parsed, dict) else {}


def resolve_entry(slug, config):
    """Return an agent's config.yaml entry with default: values applied."""
    return {**(config.get("default") or {}), **(config.get(slug) or {})}


def expand_tools(tools, groups):
    """Return tools with each known "@<group>" replaced by its members.

    Members are inserted in place. A reference to an unknown group is kept
    as written, so the frontmatter comparison and check_tool_groups both
    report it.
    """
    expanded = []
    for tool in tools:
        name = tool.removeprefix(GROUP_PREFIX)
        if tool.startswith(GROUP_PREFIX) and name in groups:
            expanded.extend(groups[name] or [])
        else:
            expanded.append(tool)
    return expanded


def resolve_tools(slug, config):
    """Return an agent's tools with defaults applied and groups expanded."""
    return expand_tools(
        resolve_entry(slug, config).get("tools") or [],
        config.get(TOOL_GROUPS_KEY) or {},
    )


def agent_slugs(config):
    """Return the config.yaml keys that configure an agent."""
    return sorted(set(config) - NON_AGENT_KEYS)


def check_tool_groups(config):
    """Return a failure for each reference to an undefined tool group."""
    groups = config.get(TOOL_GROUPS_KEY) or {}
    return [
        f"config.yaml {slug}: tool group {tool!r} is not defined "
        f"in {TOOL_GROUPS_KEY}"
        for slug in ["default", *agent_slugs(config)]
        for tool in (config.get(slug) or {}).get("tools") or []
        if tool.startswith(GROUP_PREFIX)
        and tool.removeprefix(GROUP_PREFIX) not in groups
    ]


def check_skills_exist(config):
    """Return a failure for each preloaded skill with no SKILL.md."""
    failures = []
    for slug, entry in config.items():
        if slug == TOOL_GROUPS_KEY:
            continue
        for skill in (entry or {}).get("skills") or []:
            folder = skill.removeprefix(SKILL_PREFIX)
            if not skill.startswith(SKILL_PREFIX):
                failures.append(
                    f"config.yaml {slug}: skill {skill!r} "
                    f"lacks the {SKILL_PREFIX} prefix"
                )
            elif not (SKILLS_DIR / folder / "SKILL.md").is_file():
                failures.append(
                    f"config.yaml {slug}: preloads {skill}, but "
                    f"{SKILLS_DIR / folder / 'SKILL.md'} does not exist"
                )
    return failures


def check_frontmatter(definition, config):
    """Return a failure for each frontmatter problem in one AGENT.md."""
    try:
        frontmatter = read_frontmatter(definition)
    except yaml.YAMLError as error:
        return [f"{definition}: invalid YAML frontmatter: {error}"]
    if frontmatter is None:
        return [f"{definition}: missing YAML frontmatter"]

    failures = [
        f"{definition}: unexpected frontmatter {key!r}"
        for key in sorted(set(frontmatter) - ALLOWED_KEYS)
    ]

    if not str(frontmatter.get("description") or "").strip():
        failures.append(f"{definition}: missing description")

    entry = resolve_entry(definition.parent.name, config)
    expected = {
        "name": f"credfeto-{definition.parent.name}",
        "model": entry.get("model"),
        "tools": ", ".join(resolve_tools(definition.parent.name, config)),
        "skills": list(entry.get("skills") or []),
    }
    actual = {
        "name": frontmatter.get("name"),
        "model": frontmatter.get("model"),
        "tools": frontmatter.get("tools"),
        "skills": list(frontmatter.get("skills") or []),
    }

    for field, value in expected.items():
        if actual[field] != value:
            failures.append(
                f"{definition}: {field} is {actual[field]!r}, "
                f"config.yaml expects {value!r}"
            )
    return failures


def check_agents_exist(config):
    """Return a failure for each config.yaml agent with no AGENT.md."""
    return [
        f"config.yaml lists {slug}, but "
        f"{AGENTS_DIR / slug / 'AGENT.md'} does not exist"
        for slug in agent_slugs(config)
        if not (AGENTS_DIR / slug / "AGENT.md").is_file()
    ]


def check_mechanical_tools(config):
    """Return a failure for each mechanical role granted the Skill tool."""
    return [
        f"config.yaml {slug}: mechanical role must not list the Skill tool"
        for slug in MECHANICAL_ROLES
        if "Skill" in resolve_tools(slug, config)
    ]


def main():
    """Report every problem and return a non-zero exit code if any.

    With SKILLS_ONLY=true, only check that preloaded skills exist.
    """
    config_text = (AGENTS_DIR / "config.yaml").read_text(encoding="utf8")
    config = yaml.safe_load(config_text) or {}

    failures = check_skills_exist(config)
    if os.environ.get("SKILLS_ONLY", "false") != "true":
        failures.extend(check_agents_exist(config))
        failures.extend(check_tool_groups(config))
        failures.extend(check_mechanical_tools(config))
        for definition in sorted(AGENTS_DIR.glob("*/AGENT.md")):
            failures.extend(check_frontmatter(definition, config))

    for failure in failures:
        print(f"::error::❌ {failure}")

    if failures:
        return 1

    print("✅ Agent skills and frontmatter match ai/agents/config.yaml")
    return 0


if __name__ == "__main__":
    sys.exit(main())

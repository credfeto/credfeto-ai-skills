"""Tests for check_agents.py."""

import pathlib
import tempfile
import unittest
from unittest import mock

import check_agents

DEFAULT = {
    "model": "opus",
    "tools": ["Read", "Grep", "Glob", "Skill"],
    "skills": [],
}
SKILL_FAILURE = "mechanical role must not list the Skill tool"


def mechanical_config(tools):
    """Return a config granting every mechanical role the given tools."""
    config = {"default": dict(DEFAULT)}
    for slug in check_agents.MECHANICAL_ROLES:
        config[slug] = {"name": slug, "model": "haiku", "tools": list(tools)}
    return config


class CheckMechanicalToolsTests(unittest.TestCase):
    """check_mechanical_tools rejects the Skill tool on mechanical roles."""

    def test_mechanical_roles_without_skill_pass(self):
        """No failure when no mechanical role lists Skill."""
        config = mechanical_config(["Bash"])
        self.assertEqual(check_agents.check_mechanical_tools(config), [])

    def test_mechanical_role_with_skill_fails(self):
        """A mechanical role listing Skill is reported by slug."""
        config = mechanical_config(["Bash"])
        config["committer"]["tools"] = ["Bash", "Skill"]
        self.assertEqual(
            check_agents.check_mechanical_tools(config),
            [f"config.yaml committer: {SKILL_FAILURE}"],
        )

    def test_mechanical_role_inheriting_default_skill_fails(self):
        """A mechanical role without tools inherits default's Skill."""
        config = mechanical_config(["Bash"])
        del config["changelog"]["tools"]
        self.assertEqual(
            check_agents.check_mechanical_tools(config),
            [f"config.yaml changelog: {SKILL_FAILURE}"],
        )

    def test_non_mechanical_role_with_skill_passes(self):
        """Roles outside the mechanical set may keep Skill."""
        config = mechanical_config(["Bash"])
        config["code-writer"] = {"tools": ["Bash", "Skill"]}
        self.assertEqual(check_agents.check_mechanical_tools(config), [])


class ExpandToolsTests(unittest.TestCase):
    """expand_tools replaces "@<group>" references with group members."""

    def test_group_is_expanded_in_place(self):
        """Members replace the reference at its position, in group order."""
        groups = {"g": ["x", "y"]}
        self.assertEqual(
            check_agents.expand_tools(["A", "@g", "B"], groups),
            ["A", "x", "y", "B"],
        )

    def test_tools_without_references_are_unchanged(self):
        """A list with no reference comes back as it was."""
        self.assertEqual(
            check_agents.expand_tools(["A", "g"], {"g": ["x"]}),
            ["A", "g"],
        )

    def test_unknown_group_reference_is_kept(self):
        """A reference to an undefined group is left for the checks."""
        self.assertEqual(
            check_agents.expand_tools(["A", "@missing"], {"g": ["x"]}),
            ["A", "@missing"],
        )


class CheckToolGroupsTests(unittest.TestCase):
    """check_tool_groups reports references to undefined groups."""

    def test_defined_group_passes(self):
        """No failure when every reference names a defined group."""
        config = {
            "tool_groups": {"ide": ["x"]},
            "default": {"tools": ["Read", "@ide"]},
            "code-writer": {"tools": ["@ide", "Bash"]},
        }
        self.assertEqual(check_agents.check_tool_groups(config), [])

    def test_unknown_group_fails(self):
        """A reference to an undefined group is reported by slug."""
        config = {
            "tool_groups": {"ide": ["x"]},
            "code-writer": {"tools": ["Bash", "@idee"]},
        }
        self.assertEqual(
            check_agents.check_tool_groups(config),
            [
                "config.yaml code-writer: tool group '@idee' is not "
                "defined in tool_groups"
            ],
        )

    def test_unknown_group_in_default_fails(self):
        """default: is checked as well as the agent entries."""
        config = {"default": {"tools": ["@ide"]}}
        self.assertEqual(
            check_agents.check_tool_groups(config),
            [
                "config.yaml default: tool group '@ide' is not "
                "defined in tool_groups"
            ],
        )


class ToolGroupsKeyTests(unittest.TestCase):
    """tool_groups is configuration, never an agent."""

    def test_tool_groups_is_not_an_agent(self):
        """check_agents_exist does not ask for a tool_groups AGENT.md."""
        with tempfile.TemporaryDirectory() as directory:
            with mock.patch.object(
                check_agents, "AGENTS_DIR", pathlib.Path(directory)
            ):
                self.assertEqual(
                    check_agents.check_agents_exist(
                        {"tool_groups": {"ide": ["x"]}, "default": DEFAULT}
                    ),
                    [],
                )

    def test_tool_groups_members_are_not_skills(self):
        """A group named skills is not checked as preloaded skills."""
        config = {"tool_groups": {"skills": ["not-a-skill"]}}
        self.assertEqual(check_agents.check_skills_exist(config), [])


class MechanicalToolGroupTests(unittest.TestCase):
    """check_mechanical_tools sees Skill granted through a tool group."""

    def test_mechanical_role_with_skill_in_group_fails(self):
        """A mechanical role referencing a group holding Skill is reported."""
        config = mechanical_config(["Bash"])
        config["tool_groups"] = {"loaders": ["Skill"]}
        config["committer"]["tools"] = ["Bash", "@loaders"]
        self.assertEqual(
            check_agents.check_mechanical_tools(config),
            [f"config.yaml committer: {SKILL_FAILURE}"],
        )


def write_agent(directory, config_text, tools_line):
    """Write a config.yaml and a code-writer AGENT.md; return the AGENT.md."""
    agents = pathlib.Path(directory) / "agents"
    agents.mkdir()
    (agents / "config.yaml").write_text(config_text, encoding="utf8")
    writer = agents / "code-writer"
    writer.mkdir()
    definition = writer / "AGENT.md"
    definition.write_text(
        "---\nname: credfeto-code-writer\ndescription: Writes code.\n"
        f"model: opus\ntools: {tools_line}\n---\n",
        encoding="utf8",
    )
    return definition


GROUP_CONFIG = {
    "tool_groups": {"ide": ["mcp__rider__*", "mcp__webstorm__*"]},
    "code-writer": {"model": "opus", "tools": ["Read", "@ide", "Bash"]},
}


class FrontmatterToolGroupTests(unittest.TestCase):
    """check_frontmatter compares AGENT.md with the expanded tools."""

    def check(self, tools_line):
        """Return check_frontmatter's failures for the given tools line."""
        with tempfile.TemporaryDirectory() as directory:
            definition = write_agent(directory, "", tools_line)
            return check_agents.check_frontmatter(definition, GROUP_CONFIG)

    def test_expanded_tools_match(self):
        """The fully expanded tools line passes."""
        self.assertEqual(
            self.check("Read, mcp__rider__*, mcp__webstorm__*, Bash"), []
        )

    def test_unexpanded_reference_fails(self):
        """A literal "@ide" in AGENT.md does not match."""
        failures = self.check("Read, @ide, Bash")
        self.assertEqual(len(failures), 1)
        self.assertIn("tools is 'Read, @ide, Bash'", failures[0])
        self.assertIn(
            "expects 'Read, mcp__rider__*, mcp__webstorm__*, Bash'",
            failures[0],
        )

    def test_missing_group_member_fails(self):
        """An AGENT.md missing one of the group's members does not match."""
        failures = self.check("Read, mcp__rider__*, Bash")
        self.assertEqual(len(failures), 1)
        self.assertIn("tools is 'Read, mcp__rider__*, Bash'", failures[0])


class RepositoryConfigTests(unittest.TestCase):
    """The repository's own config.yaml and agents pass every check."""

    def test_repository_config_is_valid(self):
        """main() reports no failure for the checked-in agents."""
        root = pathlib.Path(__file__).resolve().parents[3]
        agents = root / "ai" / "agents"
        skills = root / "ai" / "skills"
        with (
            mock.patch.object(check_agents, "AGENTS_DIR", agents),
            mock.patch.object(check_agents, "SKILLS_DIR", skills),
            mock.patch("builtins.print"),
        ):
            self.assertEqual(check_agents.main(), 0)


class MainTests(unittest.TestCase):
    """main() fails when a mechanical role lists Skill."""

    def test_main_fails_for_mechanical_skill(self):
        """main() returns 1 and names the role when committer lists Skill."""
        with tempfile.TemporaryDirectory() as directory:
            agents = pathlib.Path(directory) / "agents"
            agents.mkdir()
            (agents / "config.yaml").write_text(
                "default:\n  model: opus\n  tools: [Read]\n"
                "committer:\n  model: haiku\n  tools: [Bash, Skill]\n",
                encoding="utf8",
            )
            committer = agents / "committer"
            committer.mkdir()
            (committer / "AGENT.md").write_text(
                "---\nname: credfeto-committer\ndescription: Commits.\n"
                "model: haiku\ntools: Bash, Skill\n---\n",
                encoding="utf8",
            )
            skills = pathlib.Path(directory) / "skills"
            with (
                mock.patch.object(check_agents, "AGENTS_DIR", agents),
                mock.patch.object(check_agents, "SKILLS_DIR", skills),
                mock.patch("builtins.print") as printed,
            ):
                self.assertEqual(check_agents.main(), 1)
            messages = [call.args[0] for call in printed.call_args_list]
            self.assertIn(
                "::error::❌ config.yaml committer: "
                "mechanical role must not list the Skill tool",
                messages,
            )

    def test_main_fails_for_unknown_tool_group(self):
        """main() returns 1 and names the undefined group."""
        with tempfile.TemporaryDirectory() as directory:
            definition = write_agent(
                directory,
                "tool_groups:\n  ide: [mcp__rider__*]\n"
                "code-writer:\n  model: opus\n  tools: [Read, \"@idee\"]\n",
                "Read, @idee",
            )
            skills = pathlib.Path(directory) / "skills"
            with (
                mock.patch.object(
                    check_agents, "AGENTS_DIR", definition.parent.parent
                ),
                mock.patch.object(check_agents, "SKILLS_DIR", skills),
                mock.patch("builtins.print") as printed,
            ):
                self.assertEqual(check_agents.main(), 1)
            messages = [call.args[0] for call in printed.call_args_list]
            self.assertEqual(
                messages,
                [
                    "::error::❌ config.yaml code-writer: tool group "
                    "'@idee' is not defined in tool_groups"
                ],
            )


if __name__ == "__main__":
    unittest.main()

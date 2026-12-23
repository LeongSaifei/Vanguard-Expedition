"""Unit tests for export budget and content pipeline QA gates."""
import sys
from pathlib import Path
import unittest

import check_content_pipeline
import check_engineering_standards
import check_export_budget
import check_ratchet_monotonic

sys.path.insert(0, str(Path(__file__).resolve().parent / "fonts"))
import subset_runtime_fonts


class ExportBudgetTests(unittest.TestCase):
    def test_parse_presets_reads_windows_and_macos(self):
        text = check_export_budget.EXPORT_PRESETS.read_text(encoding="utf-8")
        presets = check_export_budget._parse_presets(text)
        names = [p.get("name") for p in presets]
        self.assertIn("Windows Desktop", names)
        self.assertIn("macOS", names)

    def test_repo_passes_export_budget(self):
        self.assertEqual(check_export_budget.main(), 0)

    def test_font_subset_harvester_covers_repo_and_gb2312(self):
        harvest = subset_runtime_fonts.harvest_repo_chars()
        self.assertGreater(harvest["files_scanned"], 400)
        self.assertGreater(harvest["repo_unique_chars"], 2000)
        self.assertGreater(harvest["total_subset_chars"], 4500)
        self.assertIn("远", harvest["chars"])
        self.assertIn("征", harvest["chars"])


class ContentPipelineTests(unittest.TestCase):
    def test_markup_token_validator_accepts_valid_tokens(self):
        self.assertEqual(check_content_pipeline.check_markup_tokens("消耗 [[icon:gold]]100，达到 [[level:5]] 解锁 [[term:page/camp]]"), [])

    def test_markup_token_validator_rejects_broken_tokens(self):
        self.assertTrue(check_content_pipeline.check_markup_tokens("损坏的 [[term:page/camp"))
        self.assertTrue(check_content_pipeline.check_markup_tokens("多余的 ]] 括号"))
        self.assertTrue(check_content_pipeline.check_markup_tokens("未知 [[bogus:123]] 标记"))

    def test_bond_leak_regex_catches_raw_deltas_but_allows_prose(self):
        self.assertIsNotNone(check_content_pipeline.BOND_LEAK_RE.search("完成对话后情谊+15"))
        self.assertIsNotNone(check_content_pipeline.BOND_LEAK_RE.search("好感度+10"))
        self.assertIsNotNone(check_content_pipeline.BOND_LEAK_RE.search("赠 %s 与 %s +%d 情谊"))
        self.assertIsNotNone(check_content_pipeline.BOND_LEAK_RE.search("橘猫享用鲜鱼 +%d 情谊"))
        self.assertIsNotNone(check_content_pipeline.BOND_LEAK_RE.search("奖励 +8 情谊"))
        self.assertIsNotNone(check_content_pipeline.BOND_LEAK_RE.search("本次互动 +{bond} 好感度"))
        self.assertIsNotNone(check_content_pipeline.BOND_LEAK_RE.search("情谊 +%d"))
        self.assertIsNone(check_content_pipeline.BOND_LEAK_RE.search("彼此情谊更深了一分"))
        self.assertIsNone(check_content_pipeline.BOND_LEAK_RE.search("赠 %s 与 %s，情谊愈厚"))
        self.assertIsNone(check_content_pipeline.BOND_LEAK_RE.search("橘猫享用鲜鱼，颇为受用"))

    def test_repo_passes_content_pipeline(self):
        errors, stats = check_content_pipeline.validate_repo()
        self.assertEqual(errors, [])
        self.assertEqual(stats["npcs"], 36)
        self.assertEqual(stats["stages"], 100)
        directory = Path(__file__).resolve().parents[1] / "data/expedition/stages"
        self.assertEqual(
            sorted(stage.stem for stage in directory.glob("stage_*.json")),
            [f"stage_{number:03d}" for number in range(1, 101)],
        )
        self.assertGreaterEqual(stats["forage_entries"], 30)
        self.assertGreaterEqual(stats["drop_enemies"], 45)


class GovernanceGateTests(unittest.TestCase):
    def _sample_ratchet(self) -> dict:
        return {
            "max_large_script_count": 0,
            "large_scripts_max_lines": {},
            "core_hubs_max_lines": {"scripts/models/game_model.gd": 610},
            "views_stylebox_flat_new_max": 4,
            "views_bare_create_tween_max": 1,
            "views_model_preload_max": 36,
            "views_deep_node_path_max": 51,
            "views_theme_override_max": 1925,
            "views_hardcoded_cjk_max": 75,
        }

    def test_ratchet_monotonic_allows_equal_or_tighter(self):
        base = self._sample_ratchet()
        tighter = dict(base, views_model_preload_max=30, views_deep_node_path_max=40, views_hardcoded_cjk_max=60)
        self.assertEqual(check_ratchet_monotonic.compare_ratchets(base, base), [])
        self.assertEqual(check_ratchet_monotonic.compare_ratchets(base, tighter), [])

    def test_ratchet_monotonic_blocks_any_cap_increase_or_removal(self):
        base = self._sample_ratchet()
        looser = dict(base, views_model_preload_max=37)
        self.assertTrue(check_ratchet_monotonic.compare_ratchets(base, looser))

        looser_cjk = dict(base, views_hardcoded_cjk_max=76)
        self.assertTrue(check_ratchet_monotonic.compare_ratchets(base, looser_cjk))

        looser_hub = dict(base, core_hubs_max_lines={"scripts/models/game_model.gd": 615})
        self.assertTrue(check_ratchet_monotonic.compare_ratchets(base, looser_hub))

        new_oversized = dict(base, large_scripts_max_lines={"scripts/views/foo.gd": 2050})
        self.assertTrue(check_ratchet_monotonic.compare_ratchets(base, new_oversized))

        removed_key = dict(base)
        del removed_key["views_theme_override_max"]
        self.assertTrue(check_ratchet_monotonic.compare_ratchets(base, removed_key))

    def test_repo_passes_14_engineering_red_lines(self):
        self.assertEqual(check_engineering_standards.check_hard_red_lines(), [])
        self.assertEqual(
            check_engineering_standards._extract_gd_string_literals('var s := "hello" # 中文注释'),
            ["hello"],
        )
        self.assertEqual(
            check_engineering_standards._extract_gd_string_literals('var s := "硬编码文案" # comment'),
            ["硬编码文案"],
        )

    def test_coding_style_red_line_19_accepts_valid_and_rejects_bad_names(self):
        good = (
            "## Valid script\n"
            "class_name GoodService\n"
            "extends RefCounted\n"
            "signal state_changed(rev: int)\n"
            "func do_work() -> void:\n\tpass\n"
            "func _helper_step() -> void:\n\tpass\n"
        )
        self.assertEqual(
            check_engineering_standards.check_coding_style_text("scripts/services/good_service.gd", good),
            [],
        )
        bad = (
            "## Bad script\n"
            "class_name bad_service\n"
            "extends RefCounted\n"
            "signal StateChanged()\n"
            "func DoWork() -> void:\n\tpass\n"
        )
        errs = check_engineering_standards.check_coding_style_text("scripts/services/BadFile.gd", bad)
        joined = "\n".join(errs)
        self.assertEqual(len(errs), 4)
        self.assertIn("BadFile", joined)
        self.assertIn("bad_service", joined)
        self.assertIn("StateChanged", joined)
        self.assertIn("DoWork", joined)

    def test_icon_direct_load_guard_enforces_ui_icons_ssot(self):
        # Ordinary view loading a single icon or generated index directly is blocked
        self.assertIsNotNone(
            check_engineering_standards.check_icon_load_line(
                "scripts/views/shop_bag/bag_page.gd",
                12,
                'const GOLD := preload("res://assets/icons/resources/gold.png")',
            )
        )
        self.assertIsNotNone(
            check_engineering_standards.check_icon_load_line(
                "scripts/views/shop_bag/bag_page.gd",
                13,
                'const IDX := preload("res://assets/icons/_generated/index.gd")',
            )
        )
        # Shared icons subsystem and explicit _generated/ consumers are allowed
        self.assertIsNone(
            check_engineering_standards.check_icon_load_line(
                "scripts/views/shared/icons/ui_icons.gd",
                10,
                'const Index = preload("res://assets/icons/_generated/index.gd")',
            )
        )
        self.assertIsNone(
            check_engineering_standards.check_icon_load_line(
                "scripts/views/codex/achievement_badge.gd",
                43,
                'const ARTWORK := preload("res://assets/icons/_generated/index.gd").BADGES',
            )
        )
        # Even whitelisted consumers cannot load raw non-_generated icon files directly
        self.assertIsNotNone(
            check_engineering_standards.check_icon_load_line(
                "scripts/views/codex/achievement_badge.gd",
                44,
                'const RAW := preload("res://assets/icons/badges/foo.png")',
            )
        )

    def test_personal_tool_files_stay_out_of_shared_commits(self):
        import os
        import shutil
        import subprocess
        import tempfile
        from run_qa import ARTIFACT_PATHS
        root = Path(__file__).resolve().parents[1]
        blocked = [
            ".local/saves/player.json", ".godot/imported/texture", ".tools/engine",
            ".codex/hooks.json", ".claude/settings.json", ".agents/hooks.json", ".cursor/rules/personal.mdc",
            "CLAUDE.md", "llms.txt", ".github/copilot-instructions.md", ".idea/workspace.xml",
            ".idea/shelf/change", ".idea/httpRequests/session", ".vs/session", ".vscode/settings.local.json",
            ".venv/config", ".pytest_cache/state", ".mypy_cache/state", ".ruff_cache/state",
            ".history/draft", "assets/test/.DS_Store", ".DS_Store", ".env", ".env.local", ".env.test.local",
        ]
        shared = [
            ".gitignore", ".github/workflows/test.yml", ".githooks/pre-commit", ".editorconfig",
            ".git-blame-ignore-revs", ".mailmap", ".gitattributes", "docs/.gdignore", ".env.example",
            ".vscode/tasks.json", ".idea/codeStyles/project.xml", "tools/sprite_cleanup/.gitignore",
        ]
        # A push hook in a linked worktree can export the caller's index path.
        local_vars = subprocess.check_output(["git", "rev-parse", "--local-env-vars"], cwd=root, text=True).splitlines()
        env = {key: value for key, value in os.environ.items() if key not in local_vars}
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            subprocess.run(["git", "init", "--quiet"], cwd=repo, env=env, check=True)
            for name in blocked + shared:
                path = repo / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.touch()
            shutil.copyfile(root / ".gitignore", repo / ".gitignore")
            ignored = subprocess.check_output(
                ["git", "-c", "core.excludesFile=", "check-ignore", "--no-index", "--", *blocked, *shared],
                cwd=repo, env=env, text=True,
            )
            self.assertEqual(set(ignored.splitlines()), set(blocked))
            subprocess.run(["git", "add", "--force", "--", *blocked, *shared], cwd=repo, env=env, check=True,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            staged = subprocess.check_output(["git", "ls-files", "--", *ARTIFACT_PATHS], cwd=repo, env=env, text=True)
            self.assertEqual(set(staged.splitlines()), set(blocked))

    def test_commit_msg_validator(self):
        import check_commit_msg
        self.assertEqual(check_commit_msg.validate_message("feat(qa): 新增提交校验\n"), [])
        self.assertEqual(check_commit_msg.validate_message("Merge branch 'codex/fix-issues-25-29'\n"), [])
        self.assertTrue(check_commit_msg.validate_message("WIP temp commit\n"))
        self.assertTrue(check_commit_msg.validate_message("random unstructured title\n"))
        self.assertTrue(check_commit_msg.validate_message("feat: oops\n<<<<<<< HEAD\n"))


if __name__ == "__main__":
    unittest.main()

"""Runs the release scripts in temporary repositories with a stand-in for the GitHub CLI."""
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1] / "app-release"
FAKE_GH = """#!/usr/bin/env bash
echo "$*" >> "$GH_CALLS"
if [[ "$1" == api ]]; then
  if [[ "$GH_STATE" == broken ]]; then exit 1; fi
  if [[ -n "$GH_STATE" ]]; then echo "$GH_STATE"; fi
elif [[ "$1 $2" == "release download" ]]; then
  while [[ "$1" != --dir ]]; do shift; done
  cp dist/* "$2/"
fi
"""


class AppReleaseTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.repo = self.root / "app"
        self.calls = self.root / "calls"
        self.calls.touch()
        (self.root / "bin").mkdir()
        (self.root / "bin/gh").write_text(FAKE_GH, encoding="utf-8")
        (self.root / "bin/gh").chmod(0o755)
        self.repo.mkdir()
        self.git("init", "-q", "-b", "main")
        self.write("src/VERSION", "1.2.3\n")
        self.write("docs/releases/v1.2.3.md", "Notes\n")
        self.first = self.commit()

    def git(self, *args):
        return subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.test", "-c", "commit.gpgsign=false", "-c", "tag.gpgsign=false", *args], cwd=self.repo, check=True, capture_output=True, text=True).stdout.strip()

    def write(self, name, content):
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    def commit(self):
        self.git("add", ".")
        self.git("commit", "-q", "-m", "Change")
        return self.git("rev-parse", "HEAD")

    def run_script(self, name, *args, state="", **env):
        defaults = {"GITHUB_REPOSITORY": "example/app", "GITHUB_REF": "refs/heads/main", "GITHUB_REF_TYPE": "branch", "GITHUB_REF_NAME": "main",
                    "GITHUB_EVENT_NAME": "push", "GITHUB_SHA": self.git("rev-parse", "HEAD"), "PUBLISH": "true", "BEFORE": "0" * 40}
        return subprocess.run(["bash", str(SCRIPTS / name), *args], cwd=self.repo, capture_output=True, text=True, timeout=20,
                              env={**os.environ, "PATH": f"{self.root / 'bin'}:{os.environ['PATH']}", "GH_STATE": state, "GH_CALLS": str(self.calls), **defaults, **env})

    def plan(self, **options):
        result = self.run_script("plan.sh", **options)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return dict(line.split("=", 1) for line in result.stdout.splitlines())

    def refused(self, message, **options):
        result = self.run_script("plan.sh", **options)
        self.assertEqual(result.returncode, 1)
        self.assertIn(message, result.stdout)

    def test_a_new_version_on_main_is_published(self):
        self.assertEqual(self.plan(), {"version": "1.2.3", "tag": "v1.2.3", "release": "true", "needed": "true"})

    def test_an_existing_version_is_only_checked(self):
        self.write("src/app.php", "<?php\n")
        self.commit()
        self.assertEqual(self.plan(state="published", BEFORE=self.first), {"version": "1.2.3", "tag": "v1.2.3", "release": "false", "needed": "true"})

    def test_changes_in_documents_need_no_check_unless_a_version_is_published(self):
        self.write("docs/project/status.md", "Status\n")
        self.write("README.md", "Read me\n")
        self.commit()
        self.assertEqual(self.plan(state="published", BEFORE=self.first)["needed"], "false")
        self.assertEqual(self.plan(BEFORE=self.first)["needed"], "true")
        self.assertEqual(self.plan(PUBLISH="false", GITHUB_EVENT_NAME="workflow_dispatch", BEFORE="")["needed"], "true")

    def test_a_file_that_only_looks_like_a_document_is_checked(self):
        self.write("docs/tool.sh", "echo\n")
        self.commit()
        self.assertEqual(self.plan(state="published", BEFORE=self.first)["needed"], "true")

    def test_a_manual_check_on_a_branch_publishes_nothing_and_asks_nothing(self):
        plan = self.plan(PUBLISH="false", GITHUB_REF="refs/heads/feature/x", GITHUB_REF_NAME="feature/x", GITHUB_EVENT_NAME="workflow_dispatch")
        self.assertEqual((plan["release"], plan["needed"], self.calls.read_text()), ("false", "true", ""))

    def test_publishing_is_refused_from_a_branch_for_a_wrong_tag_and_without_a_clear_answer(self):
        self.refused("only from main", GITHUB_REF="refs/heads/feature/x")
        self.refused("does not match", GITHUB_REF="refs/tags/v9.9.9", GITHUB_REF_TYPE="tag", GITHUB_REF_NAME="v9.9.9")
        self.refused("unexpected state", state="draft")
        self.assertNotEqual(self.run_script("plan.sh", state="broken").returncode, 0)

    def test_a_version_needs_a_valid_number_and_release_notes(self):
        self.write("src/VERSION", "1.2.4\n")
        self.refused("v1.2.4.md is missing")
        self.write("src/VERSION", "1.2\n")
        self.refused("not a valid version")

    def package(self, version="1.2.3"):
        name = f"app-v{version}.zip"
        self.write(f"dist/{name}", "zip")
        self.write(f"dist/{name}.sha256", f"{hashlib.sha256(b'zip').hexdigest()}  {name}\n")

    def publish(self, version="1.2.3", **options):
        return self.run_script("publish.sh", "app", "The App", version, "dist", **options)

    def test_a_release_is_created_from_the_checked_files(self):
        self.package()
        result = self.publish()
        self.assertEqual(result.returncode, 0, result.stderr)
        created = self.calls.read_text().splitlines()[-1]
        self.assertEqual(created, f"release create v1.2.3 dist/app-v1.2.3.zip dist/app-v1.2.3.zip.sha256 --repo example/app --target {self.first} --title The App v1.2.3 --notes-file docs/releases/v1.2.3.md --latest")

    def test_a_release_candidate_is_not_the_latest_release(self):
        self.write("docs/releases/v2.0.0-rc.1.md", "Notes\n")
        self.package("2.0.0-rc.1")
        self.publish("2.0.0-rc.1")
        self.assertTrue(self.calls.read_text().rstrip().endswith("--prerelease --latest=false"))

    def test_an_existing_release_is_kept(self):
        self.package()
        self.assertEqual(self.publish(state="published").returncode, 0)
        self.assertNotIn("release create", self.calls.read_text())

    def test_a_changed_file_a_draft_and_a_foreign_tag_stop_publishing(self):
        self.package()
        self.assertEqual(self.publish(state="draft").returncode, 1)
        self.write("dist/app-v1.2.3.zip", "changed")
        self.assertEqual(self.publish().returncode, 1)
        self.package()
        self.git("tag", "v1.2.3")
        self.write("src/app.php", "<?php\n")
        self.commit()
        self.assertEqual(self.publish().returncode, 1)
        self.assertNotIn("release create", self.calls.read_text())


if __name__ == "__main__":
    unittest.main()

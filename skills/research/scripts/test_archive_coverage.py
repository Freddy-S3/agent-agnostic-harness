"""Offline regressions for marking a bounded archive review complete."""

import json
from pathlib import Path
import subprocess
import sys
import unittest


CHECK = Path(__file__).with_name("check_archive_coverage.py")


def run_check(statuses, *, index_complete=True, expected=None, require_complete=True, ids=None):
    if ids is None:
        ids = [f"https://example.org/posts/{i}" for i in range(len(statuses))]
    inventory = {
        "snapshot": "https://example.org/archive, public posts as of 2026-12-18",
        "indexComplete": index_complete,
        "expectedCount": expected,
        "items": [{"id": item_id, "status": status} for item_id, status in zip(ids, statuses)],
    }
    command = [sys.executable, "-B", str(CHECK), "-"]
    if require_complete:
        command.append("--require-complete")
    return subprocess.run(command, input=json.dumps(inventory), capture_output=True, text=True)


class ArchiveCoverageTests(unittest.TestCase):
    def test_first_page_cannot_be_the_whole_archive(self):
        result = run_check(["body-read"] * 24, expected=30)
        self.assertEqual(result.returncode, 1, result.stderr)
        summary = json.loads(result.stdout)
        self.assertEqual(summary["inventoried"], 24)
        self.assertEqual(summary["denominator"], 30)
        self.assertEqual(summary["missingFromInventory"], 6)
        self.assertFalse(summary["inventoryComplete"])
        self.assertFalse(summary["allBodiesRead"])

    def test_screening_failed_fetches_and_pending_are_not_body_reads(self):
        result = run_check(["body-read", "screened", "inaccessible", "pending"])
        self.assertEqual(result.returncode, 1, result.stderr)
        summary = json.loads(result.stdout)
        self.assertTrue(summary["inventoryComplete"])
        self.assertEqual(summary["denominator"], 4)
        self.assertEqual(summary["counts"], dict.fromkeys(
            ["body-read", "screened", "inaccessible", "pending"], 1
        ))
        self.assertFalse(summary["allBodiesRead"])

    def test_unfinished_index_without_official_count_reports_unknown_total(self):
        result = run_check(["body-read"], index_complete=False, require_complete=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        summary = json.loads(result.stdout)
        self.assertEqual(summary["inventoried"], 1)
        self.assertIsNone(summary["denominator"])
        self.assertIsNone(summary["missingFromInventory"])
        self.assertFalse(summary["allBodiesRead"])

    def test_a_matching_count_cannot_replace_terminal_pagination_evidence(self):
        result = run_check(["body-read"] * 3, index_complete=False, expected=3)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertFalse(json.loads(result.stdout)["allBodiesRead"])

    def test_duplicate_ids_cannot_inflate_coverage(self):
        result = run_check(["body-read"] * 2, expected=2, ids=["same", "same"])
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("duplicate", result.stderr)

    def test_unknown_status_cannot_count_as_evidence(self):
        result = run_check(["headline only"])
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("status", result.stderr)

    def test_all_thirty_bodies_in_verified_snapshot_pass(self):
        result = run_check(["body-read"] * 30, expected=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        summary = json.loads(result.stdout)
        self.assertEqual(summary["counts"]["body-read"], 30)
        self.assertEqual(summary["missingFromInventory"], 0)
        self.assertTrue(summary["allBodiesRead"])


if __name__ == "__main__":
    unittest.main()

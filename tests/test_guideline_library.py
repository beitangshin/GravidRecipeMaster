from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from gravid_recipe_master.guideline_library import search_guidelines, sync_guidelines


class GuidelineLibraryTests(unittest.TestCase):
    def test_sync_extracts_html_and_builds_searchable_citations(self) -> None:
        manifest = {
            "schema_version": 1,
            "sources": [
                {
                    "id": "official_test",
                    "title": "Official Pregnancy Food Safety",
                    "organization": "Example Health Authority",
                    "jurisdiction": "Test",
                    "language": "en",
                    "source_type": "html",
                    "url": "https://example.test/pregnancy",
                    "published_date": "2026-01-01",
                    "reviewed_date": "2026-01-01",
                    "priority": 100,
                    "evidence_status": "current_official",
                    "refresh_days": 30,
                    "topics": ["pregnancy", "food safety", "listeria"],
                    "license_note": "Test fixture",
                }
            ],
        }
        html = b"""
        <html><body><nav>Navigation noise</nav><main>
        <h1>Pregnancy food safety</h1>
        <p>Pregnant people should use safe food handling to reduce Listeria risk.</p>
        <p>Keep refrigerated food cold and cook food according to official guidance.</p>
        <p>This evidence page explains safer ingredient choices, careful storage, clean preparation, and thorough cooking for pregnancy.</p>
        <p>Readers should discuss individual medical risks, allergies, and symptoms with a qualified health professional.</p>
        </main></body></html>
        """
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            manifest_path = root / "sources.json"
            database_path = root / "guidelines.sqlite"
            raw_dir = root / "raw"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            with patch(
                "gravid_recipe_master.guideline_library._download",
                return_value=(html, "https://example.test/pregnancy", "text/html"),
            ), patch("gravid_recipe_master.guideline_library.DEFAULT_LOCK", root / "lock.json"), patch(
                "gravid_recipe_master.guideline_library.DEFAULT_REPORT", root / "report.json"
            ):
                summary = sync_guidelines(manifest_path, database_path, raw_dir)
            self.assertEqual(summary["document_count"], 1)
            self.assertEqual(summary["failed_count"], 0)
            results = search_guidelines(database_path, "pregnancy listeria")
            self.assertTrue(results)
            self.assertIn("【LOCAL:official_test:web:c", results[0]["citation_key"])
            self.assertNotIn("Navigation noise", results[0]["excerpt"])


if __name__ == "__main__":
    unittest.main()

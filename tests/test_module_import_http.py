"""Exercise the actual authenticated dashboard routes without a game/provider."""

import importlib
import io
import json
from pathlib import Path
import time
import unittest
from urllib.error import HTTPError
import zipfile

_http = importlib.import_module("test_recovery_http")
_fixtures = importlib.import_module("test_module_import")


class ModuleHTTPTests(unittest.TestCase):
    setUp = _http.RecoveryHTTPTests.setUp
    tearDown = _http.RecoveryHTTPTests.tearDown
    start = _http.RecoveryHTTPTests.start
    halt = _http.RecoveryHTTPTests.halt
    request = _http.RecoveryHTTPTests.request

    def wait_for_import(self, ident):
        for _ in range(200):
            status = self.request("/api/module-import/status?id=" + ident)
            if status["state"] != "working":
                self.assertEqual(status["state"], "complete", status)
                return status
            time.sleep(0.02)
        self.fail("Background conversion did not complete")

    def test_upload_review_apply_export_and_dashboard_routes(self):
        source = self.root / "world.mod"
        _fixtures.fixture(source)
        self.start()
        self.assertIn(b"Module Conversion", self.request("/"))
        self.assertIn(b"Import and review", self.request("/module-conversion.js"))
        result = self.request(
            "/api/module-import/upload?name=world.mod",
            source.read_bytes(),
            content_type="application/octet-stream",
        )
        ident = result["id"]
        self.wait_for_import(ident)
        report = self.request("/api/module-import/report?id=" + ident)
        review = self.request("/api/module-import/review?id=" + ident)
        self.assertEqual(report["module"]["name"], "Test PW")
        review["npcs"][0]["profile"]["personality"] = "Patient but suspicious."
        saved = self.request("/api/module-import/save", {"id": ident, "review": review})
        result = self.request(
            "/api/module-import/apply", {"id": ident, "revision": saved["revision"]}
        )
        self.assertEqual(result["profiles"], 2)
        self.request("/api/module-import/export", {"id": ident})
        status = self.wait_for_import(ident)
        self.assertFalse(status["compiled"])
        payload = self.request("/api/module-import/download?id=" + ident)
        with zipfile.ZipFile(io.BytesIO(payload)) as bundle:
            self.assertEqual(bundle.read("original.mod"), source.read_bytes())
            self.assertIn("INSTALL.md", bundle.namelist())
            self.assertIn("scripts/rw_import.nss", bundle.namelist())
            self.assertIn("scripts/rw_slots.nss", bundle.namelist())
            self.assertNotIn("ai_world.mod", bundle.namelist())
            self.assertEqual(
                json.loads(bundle.read("review.json"))["npcs"][0]["profile"][
                    "personality"
                ],
                "Patient but suspicious.",
            )
        self.assertTrue(self.request("/api/module-import/scripts?id=" + ident))

    def test_import_requires_login_and_same_origin(self):
        self.start(authenticate=False)
        with self.assertRaises(HTTPError) as error:
            self.request("/api/module-imports")
        self.assertEqual(error.exception.code, 401)
        self.request("/api/login", {"password": "roleweaver"})
        with self.assertRaises(HTTPError) as error:
            self.request(
                "/api/module-import/path",
                {"path": "ignored.mod"},
                origin="https://outside.invalid",
            )
        self.assertEqual(error.exception.code, 403)
        with self.assertRaises(HTTPError) as error:
            self.request("/api/module-import/status?id=../elsewhere")
        self.assertEqual(error.exception.code, 400)

    def test_dialogue_filter_survives_upload_and_is_shown_in_review(self):
        from tests.test_module_eligibility import filtered_fixture

        source = self.root / "filtered.mod"
        filtered_fixture(source)
        self.start()
        result = self.request(
            "/api/module-import/upload?name=filtered.mod&npc_filter=dialogue_nonhostile",
            source.read_bytes(),
            content_type="application/octet-stream",
        )
        self.wait_for_import(result["id"])
        review = self.request("/api/module-import/review?id=" + result["id"])
        self.assertEqual(review["npc_filter"], "dialogue_nonhostile")
        self.assertEqual(sum(row["enabled"] for row in review["npcs"]), 2)


if __name__ == "__main__":
    unittest.main()

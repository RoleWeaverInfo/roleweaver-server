import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from roleweaver.llm_settings import Settings
from roleweaver import provider


class ClaudeSetupTests(unittest.TestCase):
    def test_saved_key_model_list_and_messages_use_matching_workspace(self):
        with tempfile.TemporaryDirectory() as d:
            s = Settings(Path(d), dict(provider="offline"))
            body = dict(
                service="claude",
                model="claude-test",
                api_key="unit-test-key",
                key_action="replace",
                workspace_id="wrk_demo",
                revision=s.data["revision"],
            )
            config = s.save(body)
            self.assertEqual(config["_anthropic_workspace"], "wrk_demo")
            self.assertNotIn("unit-test-key", json.dumps(s.status()))
            loaded = Settings(Path(d), dict(provider="offline"))
            self.assertEqual(loaded.runtime()["_api_key"], "unit-test-key")

            def models(req, timeout):
                self.assertEqual(req.full_url, "https://api.anthropic.com/v1/models")
                self.assertEqual(req.get_header("Anthropic-workspace-id"), "wrk_demo")
                self.assertEqual(req.get_header("X-api-key"), "unit-test-key")
                return io.BytesIO(b'{"data":[{"id":"claude-test"}]}')

            def message(req, timeout):
                self.assertEqual(req.full_url, "https://api.anthropic.com/v1/messages")
                self.assertEqual(req.get_header("Anthropic-workspace-id"), "wrk_demo")
                payload = json.loads(req.data)
                self.assertEqual(payload["model"], "claude-test")
                self.assertNotIn("response_format", payload)
                return io.BytesIO(
                    json.dumps(
                        dict(
                            content=[
                                dict(type="text", text='{"speech":"Hello","action":""}')
                            ],
                            stop_reason="end_turn",
                            usage=dict(input_tokens=8, output_tokens=7),
                        )
                    ).encode()
                )

            with patch("roleweaver.llm_settings.open_url", side_effect=models):
                self.assertEqual(s.probe(body, models=True)["models"], ["claude-test"])
            with patch("roleweaver.provider.open_url", side_effect=message):
                self.assertTrue(s.probe(body)["ok"])
            self.assertEqual(
                s.runtime("openai", s.data["profiles"]["openai"])[
                    "_anthropic_workspace"
                ],
                "",
            )
            for invalid in ("bad\r\nHeader: value", "bad space", 123):
                with self.assertRaises(ValueError):
                    s.candidate(dict(body, workspace_id=invalid))


if __name__ == "__main__":
    unittest.main()

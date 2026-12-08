"""Offline tests for Gemini classification, API integration and result handling."""
import base64
import contextlib
import io
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch
from urllib.error import HTTPError

from PIL import Image

import gemini_backend
import main


class GeminiIntegrationTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.image_path = Path(self.directory.name) / "sample.png"
        Image.new("RGBA", (4, 3), (10, 20, 30, 0)).save(self.image_path)

    def test_injected_generator_preserves_result_shape(self):
        result = main.generate_description(
            self.image_path,
            caption_generator=lambda image: f"  {image.mode} markings on a wall  ",
        )

        self.assertEqual(result["vlm"]["description"], "RGB markings on a wall")
        self.assertEqual(result["diagnostics"]["model"], "injected caption_generator")
        self.assertIsNone(result["diagnostics"]["model_revision"])
        self.assertEqual(result["diagnostics"]["generation_settings"], {})
        self.assertEqual(result["diagnostics"]["image_width"], 4)
        self.assertEqual(result["diagnostics"]["image_height"], 3)

    def test_api_request_uses_secret_header_and_inline_image(self):
        response = Mock()
        response.__enter__ = Mock(return_value=response)
        response.__exit__ = Mock(return_value=False)
        response.read.return_value = json.dumps(
            {"candidates": [{"content": {"parts": [{"text": "visible markings"}]}}]}
        ).encode()
        with patch.dict(os.environ, {"GEMINI_API_KEY": "test-key"}, clear=True):
            with patch.object(gemini_backend, "urlopen", return_value=response) as call:
                caption = gemini_backend.generate_caption(Image.new("RGB", (4, 3)))

        self.assertEqual(caption, "visible markings")
        request = call.call_args.args[0]
        self.assertEqual(request.full_url, gemini_backend.API_URL)
        self.assertEqual(request.get_header("X-goog-api-key"), "test-key")
        self.assertEqual(call.call_args.kwargs["timeout"], gemini_backend.API_TIMEOUT_SECONDS)
        body = json.loads(request.data)
        parts = body["contents"][0]["parts"]
        self.assertEqual(parts[0]["text"], gemini_backend.PROMPT)
        self.assertIn("clearly legible words exactly", gemini_backend.PROMPT)
        self.assertIn("If no words are visible", gemini_backend.PROMPT)
        self.assertIn("never guess or complete missing letters", gemini_backend.PROMPT)
        image_part = parts[1]["inline_data"]
        self.assertEqual(image_part["mime_type"], "image/jpeg")
        encoded_image = base64.b64decode(image_part["data"])
        with Image.open(io.BytesIO(encoded_image)) as decoded_image:
            self.assertEqual(decoded_image.format, "JPEG")
            self.assertEqual(decoded_image.size, (4, 3))
        self.assertEqual(body["generationConfig"], gemini_backend.GENERATION_SETTINGS)
        self.assertNotIn("test-key", request.data.decode())

    def test_missing_api_key_fails_before_network_request(self):
        with patch.dict(os.environ, {}, clear=True), patch.object(
            gemini_backend, "ENV_FILE", str(Path(self.directory.name) / "none.env")
        ):
            with patch.object(gemini_backend, "urlopen") as call:
                with self.assertRaisesRegex(
                    main.DescriptionGenerationError, "GEMINI_API_KEY"
                ):
                    main.generate_description(self.image_path)
        call.assert_not_called()

    def test_api_errors_are_typed_and_do_not_include_response_body(self):
        error = HTTPError(
            gemini_backend.API_URL, 401, "Unauthorized", {}, io.BytesIO(b"secret body")
        )
        with patch.dict(os.environ, {"GEMINI_API_KEY": "test-key"}, clear=True):
            with patch.object(gemini_backend, "urlopen", side_effect=error):
                with self.assertRaisesRegex(
                    main.DescriptionGenerationError, "HTTP 401"
                ) as raised:
                    main.generate_description(self.image_path)
        self.assertNotIn("secret body", str(raised.exception))
        self.assertNotIn("test-key", str(raised.exception))

    def test_api_retries_503_and_honors_retry_after(self):
        error = HTTPError(
            gemini_backend.API_URL,
            503,
            "Unavailable",
            {"Retry-After": "2"},
            io.BytesIO(b'{"error":"busy"}'),
        )
        response = Mock()
        response.__enter__ = Mock(return_value=response)
        response.__exit__ = Mock(return_value=False)
        response.read.return_value = json.dumps(
            {"candidates": [{"content": {"parts": [{"text": "visible markings"}]}}]}
        ).encode()
        with patch.dict(os.environ, {"GEMINI_API_KEY": "test-key"}, clear=True):
            with patch.object(
                gemini_backend, "urlopen", side_effect=[error, response]
            ) as call:
                with patch.object(gemini_backend.time, "sleep") as sleep:
                    caption = gemini_backend.generate_caption(Image.new("RGB", (4, 3)))

        self.assertEqual(caption, "visible markings")
        self.assertEqual(call.call_count, 2)
        sleep.assert_called_once_with(2.0)

    def test_api_retries_429_using_google_retry_info(self):
        error_body = {
            "error": {
                "details": [
                    {
                        "@type": "type.googleapis.com/google.rpc.RetryInfo",
                        "retryDelay": "44s",
                    }
                ]
            }
        }
        error = HTTPError(
            gemini_backend.API_URL,
            429,
            "Too Many Requests",
            {},
            io.BytesIO(json.dumps(error_body).encode()),
        )
        response = Mock()
        response.__enter__ = Mock(return_value=response)
        response.__exit__ = Mock(return_value=False)
        response.read.return_value = json.dumps(
            {"candidates": [{"content": {"parts": [{"text": "visible markings"}]}}]}
        ).encode()
        with patch.dict(os.environ, {"GEMINI_API_KEY": "test-key"}, clear=True):
            with patch.object(
                gemini_backend, "urlopen", side_effect=[error, response]
            ) as call:
                with patch.object(gemini_backend.time, "sleep") as sleep:
                    caption = gemini_backend.generate_caption(Image.new("RGB", (4, 3)))

        self.assertEqual(caption, "visible markings")
        self.assertEqual(call.call_count, 2)
        sleep.assert_called_once_with(44.0)

    def test_api_falls_back_for_429_and_503(self):
        response = Mock()
        response.__enter__ = Mock(return_value=response)
        response.__exit__ = Mock(return_value=False)
        response.read.return_value = json.dumps(
            {"candidates": [{"content": {"parts": [{"text": "fallback caption"}]}}]}
        ).encode()

        for status in (429, 503):
            with self.subTest(status=status):
                error = HTTPError(
                    gemini_backend.API_URL,
                    status,
                    "Retryable error",
                    {"Retry-After": "0"},
                    io.BytesIO(b'{"error":"retryable"}'),
                )
                with patch.dict(os.environ, {"GEMINI_API_KEY": "test-key"}, clear=True):
                    with patch.object(gemini_backend, "API_MAX_ATTEMPTS", 1):
                        with patch.object(
                            gemini_backend, "urlopen", side_effect=[error, response]
                        ) as call:
                            result = main.generate_description(self.image_path)

                self.assertEqual(result["vlm"]["description"], "fallback caption")
                self.assertEqual(
                    result["diagnostics"]["model"], gemini_backend.FALLBACK_MODEL_NAME
                )
                self.assertEqual(call.call_count, 2)
                self.assertIn(gemini_backend.MODEL_NAME, call.call_args_list[0].args[0].full_url)
                self.assertIn(
                    gemini_backend.FALLBACK_MODEL_NAME,
                    call.call_args_list[1].args[0].full_url,
                )

    def test_api_stops_after_maximum_503_attempts(self):
        errors = [
            HTTPError(
                gemini_backend.API_URL,
                503,
                "Unavailable",
                {},
                io.BytesIO(b'{"error":"busy"}'),
            )
            for _ in range(gemini_backend.API_MAX_ATTEMPTS * 2)
        ]
        with patch.dict(os.environ, {"GEMINI_API_KEY": "test-key"}, clear=True):
            with patch.object(gemini_backend, "urlopen", side_effect=errors) as call:
                with patch.object(gemini_backend.time, "sleep") as sleep:
                    with patch.object(gemini_backend.random, "uniform", return_value=0.5):
                        with self.assertRaisesRegex(
                            gemini_backend.GeminiAPIError, "HTTP 503"
                        ):
                            gemini_backend.generate_caption(Image.new("RGB", (4, 3)))

        self.assertEqual(call.call_count, gemini_backend.API_MAX_ATTEMPTS * 2)
        self.assertEqual(sleep.call_count, (gemini_backend.API_MAX_ATTEMPTS - 1) * 2)

    def test_empty_api_response_is_a_failure(self):
        response = Mock()
        response.__enter__ = Mock(return_value=response)
        response.__exit__ = Mock(return_value=False)
        response.read.return_value = b'{"candidates":[]}'
        with patch.dict(os.environ, {"GEMINI_API_KEY": "test-key"}, clear=True):
            with patch.object(gemini_backend, "urlopen", return_value=response):
                with self.assertRaisesRegex(
                    main.DescriptionGenerationError, "no caption candidates"
                ):
                    main.generate_description(self.image_path)

    def test_cli_writes_only_successful_gemini_result(self):
        output_path = Path(self.directory.name) / "result.json"
        with patch.object(
            main, "generate_description",
            return_value={
                "vlm": {"description": "Gemini caption"},
                "diagnostics": {"model": gemini_backend.MODEL_NAME},
            },
        ) as generate, contextlib.redirect_stdout(io.StringIO()):
            status = main.main(
                [str(self.image_path), "--model", "gemini", "--output", str(output_path)]
            )

        self.assertEqual(status, 0)
        self.assertEqual(json.loads(output_path.read_text())["vlm"]["description"], "Gemini caption")
        generate.assert_called_once_with(self.image_path, backend="gemini")

    def test_cli_rejects_replaced_backends(self):
        for old_backend in ("blip", "smolvlm2"):
            with self.subTest(old_backend=old_backend):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as raised:
                        main.main([str(self.image_path), "--model", old_backend])
                self.assertEqual(raised.exception.code, 2)

    def test_json_answer_gives_category_and_description(self):
        for category in ("graffiti", "litter", "neither", "uncertain"):
            with self.subTest(category=category):
                answer = json.dumps({"category": category.upper(), "description": " A thing. "})
                result = main.generate_description(
                    self.image_path, caption_generator=lambda image: answer
                )
                self.assertEqual(result["classification"], {"category": category})
                self.assertEqual(result["vlm"], {"description": "A thing."})

    def test_unknown_category_or_plain_text_becomes_uncertain(self):
        for answer in (
            json.dumps({"category": "pothole", "description": "A hole in the road."}),
            "A hole in the road.",
        ):
            with self.subTest(answer=answer):
                result = main.generate_description(
                    self.image_path, caption_generator=lambda image: answer
                )
                self.assertEqual(result["classification"]["category"], "uncertain")
                self.assertEqual(result["vlm"]["description"], "A hole in the road.")

    def test_json_answer_without_description_is_a_failure(self):
        with self.assertRaisesRegex(main.DescriptionGenerationError, "empty description"):
            main.generate_description(
                self.image_path,
                caption_generator=lambda image: json.dumps({"category": "litter"}),
            )

    def test_prompt_covers_only_graffiti_and_litter(self):
        self.assertEqual(
            gemini_backend.CATEGORIES, ("graffiti", "litter", "neither", "uncertain")
        )
        self.assertIn('"graffiti"', gemini_backend.PROMPT)
        self.assertIn('"litter"', gemini_backend.PROMPT)
        self.assertEqual(gemini_backend.GENERATION_SETTINGS["responseMimeType"], "application/json")
    def test_api_key_comes_from_env_var_then_env_file(self):
        env_file = Path(self.directory.name) / ".env"
        env_file.write_text('# comment\nGEMINI_API_KEY="file-key"\n')
        with patch.dict(os.environ, {}, clear=True):
            self.assertEqual(gemini_backend.load_api_key(str(env_file)), "file-key")
            self.assertEqual(gemini_backend.load_api_key(str(env_file) + ".missing"), "")
        with patch.dict(os.environ, {"GEMINI_API_KEY": "env-key"}, clear=True):
            self.assertEqual(gemini_backend.load_api_key(str(env_file)), "env-key")

if __name__ == "__main__":
    unittest.main()

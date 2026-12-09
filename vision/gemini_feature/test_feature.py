import contextlib
import io
import inspect
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

from . import backend
from . import main as feature_main


class GeminiFeatureTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.image_path = Path(self.directory.name) / "image.png"
        Image.new("L", (4, 3), 128).save(self.image_path)

    def test_feature_normalizes_image_and_returns_gemini_diagnostics(self):
        with patch(
            "gemini_feature.main.generate_caption_with_model",
            return_value=("  Litter on grass.  ", backend.MODEL_NAME, None, 10.0),
        ) as generate_caption:
            result = feature_main.generate_description(
                self.image_path, selected_category="litter"
            )

        image = generate_caption.call_args.args[0]
        self.assertEqual(image.mode, "RGB")
        self.assertEqual(generate_caption.call_args.args[1], "litter")
        self.assertEqual(result["vlm"]["description"], "Litter on grass.")
        self.assertEqual(result["diagnostics"]["model"], backend.MODEL_NAME)
        self.assertEqual(result["diagnostics"]["image_width"], 4)
        self.assertEqual(result["diagnostics"]["selected_category"], "litter")

    def test_gemini_failure_is_reported(self):
        with patch(
            "gemini_feature.main.generate_caption_with_model",
            side_effect=backend.GeminiAPIError("request failed"),
        ):
            with self.assertRaisesRegex(
                feature_main.DescriptionGenerationError, "Gemini description failed"
            ):
                feature_main.generate_description(self.image_path)

    def test_rate_limit_uses_fallback_model(self):
        with (
            patch.dict("os.environ", {"GEMINI_API_KEY": "test-key"}),
            patch(
                "gemini_feature.backend._generate_caption_for_model",
                side_effect=[
                    backend._GeminiHTTPError(429),
                    ("Fallback caption.", {"totalTokenCount": 4}, 12.5),
                ],
            ) as generate_caption,
        ):
            result = backend.generate_caption_with_model(
                Image.new("RGB", (4, 3)), "litter"
            )

        self.assertEqual(
            result,
            (
                "Fallback caption.",
                backend.FALLBACK_MODEL_NAME,
                {"totalTokenCount": 4},
                12.5,
            ),
        )
        self.assertEqual(
            [call.args[2] for call in generate_caption.call_args_list],
            [backend.MODEL_NAME, backend.FALLBACK_MODEL_NAME],
        )

    def test_non_rate_limit_error_does_not_use_fallback(self):
        with (
            patch.dict("os.environ", {"GEMINI_API_KEY": "test-key"}),
            patch(
                "gemini_feature.backend._generate_caption_for_model",
                side_effect=backend._GeminiHTTPError(500),
            ) as generate_caption,
            self.assertRaisesRegex(backend.GeminiAPIError, "HTTP 500"),
        ):
            backend.generate_caption_with_model(Image.new("RGB", (4, 3)), "litter")

        generate_caption.assert_called_once()

    def test_cli_writes_result_for_selected_category(self):
        output_path = Path(self.directory.name) / "result.json"
        with (
            patch(
                "gemini_feature.main.generate_caption_with_model",
                return_value=("Graffiti on brick.", backend.MODEL_NAME, None, 10.0),
            ) as generate_caption,
            contextlib.redirect_stdout(io.StringIO()),
        ):
            status = feature_main.main(
                [str(self.image_path), "--category", "graffiti", "--output", str(output_path)]
            )

        self.assertEqual(status, 0)
        self.assertEqual(generate_caption.call_args.args[1], "graffiti")
        result = json.loads(output_path.read_text(encoding="utf-8"))
        self.assertEqual(result["diagnostics"]["model"], backend.MODEL_NAME)

    def test_cli_failure_does_not_write_result(self):
        output_path = Path(self.directory.name) / "result.json"
        with (
            patch(
                "gemini_feature.main.generate_caption_with_model",
                side_effect=backend.GeminiAPIError("request failed"),
            ),
            contextlib.redirect_stderr(io.StringIO()),
        ):
            status = feature_main.main(
                [str(self.image_path), "--output", str(output_path)]
            )

        self.assertEqual(status, 1)
        self.assertFalse(output_path.exists())

    def test_only_gemini_backend_is_exposed(self):
        self.assertNotIn(
            "backend", inspect.signature(feature_main.generate_description).parameters
        )
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as raised:
            feature_main.main([str(self.image_path), "--model", "blip"])
        self.assertEqual(raised.exception.code, 2)

    def test_fallback_request_uses_gemini_2_5_thinking_settings(self):
        with (
            patch.dict("os.environ", {"GEMINI_API_KEY": "test-key"}),
            patch(
                "gemini_feature.backend._generate_caption_for_model",
                side_effect=[
                    backend._GeminiHTTPError(503),
                    ("Fallback caption.", None, 1.0),
                ],
            ) as generate_caption,
        ):
            backend.generate_caption_with_model(Image.new("RGB", (4, 3)), "graffiti")

        primary, fallback = (call.args[0] for call in generate_caption.call_args_list)
        self.assertEqual(
            primary["generationConfig"]["thinkingConfig"], {"thinkingLevel": "minimal"}
        )
        self.assertEqual(
            fallback["generationConfig"]["thinkingConfig"], {"thinkingBudget": 0}
        )

    def test_api_key_is_read_from_env_file(self):
        env_file = Path(self.directory.name) / ".env"
        env_file.write_text('GEMINI_API_KEY="from-file"\n', encoding="utf-8")
        with patch.dict("os.environ", {"GEMINI_API_KEY": ""}):
            self.assertEqual(backend.load_api_key(str(env_file)), "from-file")
        with patch.dict("os.environ", {"GEMINI_API_KEY": "from-env"}):
            self.assertEqual(backend.load_api_key(str(env_file)), "from-env")

    def test_missing_key_is_reported(self):
        with (
            patch.dict("os.environ", {"GEMINI_API_KEY": ""}),
            patch.object(backend, "ENV_FILE", str(Path(self.directory.name) / "none")),
            self.assertRaisesRegex(backend.GeminiAPIError, "GEMINI_API_KEY"),
        ):
            backend.generate_caption_with_model(Image.new("RGB", (4, 3)), "litter")

    def test_only_graffiti_and_litter_are_supported(self):
        self.assertEqual(backend.SUPPORTED_CATEGORIES, ("graffiti", "litter"))
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            feature_main.main([str(self.image_path), "--category", "pothole"])

    def test_cli_accepts_mac_app_arguments(self):
        """The Mac app runs: main.py PHOTO --output RESULT --model gemini."""
        output_path = Path(self.directory.name) / "result.json"
        with (
            patch(
                "gemini_feature.main.generate_caption_with_model",
                return_value=("Graffiti on brick.", backend.MODEL_NAME, None, 1.0),
            ),
            contextlib.redirect_stdout(io.StringIO()),
        ):
            status = feature_main.main(
                [str(self.image_path), "--output", str(output_path), "--model", "gemini"]
            )
        self.assertEqual(status, 0)
        result = json.loads(output_path.read_text(encoding="utf-8"))
        self.assertEqual(result["vlm"]["description"], "Graffiti on brick.")


if __name__ == "__main__":
    unittest.main()
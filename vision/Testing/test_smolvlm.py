"""Offline adapter/selection tests; captions here are fixtures, not inference."""
import contextlib
import importlib
import inspect
import io
import json
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
import main


class SelectionTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.image = Path(self.directory.name) / "sample.png"
        Image.new("L", (4, 3), 128).save(self.image)

    def test_default_still_calls_blip(self):
        with patch.object(main, "generate_blip_caption", return_value="BLIP fixture") as blip:
            result = main.generate_description(self.image)
        blip.assert_called_once()
        self.assertEqual(result["diagnostics"]["model"], main.MODEL_NAME)

    def test_explicit_smol_calls_real_adapter_and_reports_pin(self):
        self.assertIsNotNone(importlib.util.find_spec("smolvlm_backend"), "SmolVLM2 adapter is not implemented")
        backend = importlib.import_module("smolvlm_backend")
        with patch.object(backend, "generate_caption", return_value="Smol fixture") as caption:
            result = main.generate_description(self.image, backend="smolvlm2")
        self.assertEqual(caption.call_args.args[0].mode, "RGB")
        self.assertEqual(result["vlm"]["description"], "Smol fixture")
        self.assertEqual(result["diagnostics"]["model"], backend.MODEL_NAME)
        self.assertEqual(result["diagnostics"]["model_revision"], backend.MODEL_REVISION)
        self.assertEqual(result["diagnostics"]["generation_settings"], backend.GENERATION_SETTINGS)

    def test_injection_wins_without_claiming_smol_inference(self):
        self.assertIn("backend", inspect.signature(main.generate_description).parameters)
        result = main.generate_description(
            self.image, backend="smolvlm2", caption_generator=lambda image: " fixture "
        )
        self.assertEqual(result["vlm"]["description"], "fixture")
        self.assertEqual(result["diagnostics"]["model"], "injected caption_generator")
        self.assertIsNone(result["diagnostics"]["model_revision"])
        self.assertEqual(result["diagnostics"]["generation_settings"], {})

    def test_invalid_backend_is_typed_failure(self):
        self.assertIn("backend", inspect.signature(main.generate_description).parameters)
        with self.assertRaisesRegex(main.DescriptionGenerationError, "backend"):
            main.generate_description(self.image, backend="typo")

    def test_smol_failures_are_module_local_typed_failure(self):
        self.assertIsNotNone(importlib.util.find_spec("smolvlm_backend"), "SmolVLM2 adapter is not implemented")
        backend = importlib.import_module("smolvlm_backend")
        for failure in (ImportError("dependency missing"), OSError("download failed"), RuntimeError("inference failed")):
            with self.subTest(failure=failure), patch.object(backend, "generate_caption", side_effect=failure):
                with self.assertRaisesRegex(main.DescriptionGenerationError, "smolvlm2") as raised:
                    main.generate_description(self.image, backend="smolvlm2")
                self.assertIs(raised.exception.__cause__, failure)

    def test_empty_smol_is_typed_failure(self):
        self.assertIsNotNone(importlib.util.find_spec("smolvlm_backend"), "SmolVLM2 adapter is not implemented")
        backend = importlib.import_module("smolvlm_backend")
        for value in ("", " \n", None):
            with self.subTest(value=value), patch.object(backend, "generate_caption", return_value=value):
                with self.assertRaises(main.DescriptionGenerationError):
                    main.generate_description(self.image, backend="smolvlm2")

    def test_cli_explicit_model_uses_selection(self):
        self.assertIsNotNone(importlib.util.find_spec("smolvlm_backend"), "SmolVLM2 adapter is not implemented")
        backend = importlib.import_module("smolvlm_backend")
        output = Path(self.directory.name) / "result.json"
        with patch.object(backend, "generate_caption", return_value="fixture"), contextlib.redirect_stdout(io.StringIO()):
            status = main.main([str(self.image), "--model", "smolvlm2", "--output", str(output)])
        self.assertEqual(status, 0)
        self.assertEqual(json.loads(output.read_text())["diagnostics"]["model"], backend.MODEL_NAME)

    def test_cli_smol_failure_does_not_write(self):
        self.assertIsNotNone(importlib.util.find_spec("smolvlm_backend"), "SmolVLM2 adapter is not implemented")
        backend = importlib.import_module("smolvlm_backend")
        output = Path(self.directory.name) / "result.json"
        with patch.object(backend, "generate_caption", side_effect=RuntimeError("failed")), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(main.main([str(self.image), "--model", "smolvlm2", "--output", str(output)]), 1)
        self.assertFalse(output.exists())

    def test_cli_rejects_unknown_model(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as raised:
            main.main([str(self.image), "--model", "typo"])
        self.assertEqual(raised.exception.code, 2)


class AdapterTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(importlib.util.find_spec("smolvlm_backend"), "SmolVLM2 adapter is not implemented")
        self.backend = importlib.import_module("smolvlm_backend")
        self.backend._load_model.cache_clear()
        self.addCleanup(self.backend._load_model.cache_clear)
        import torch
        self.torch = torch
        self.processor = Mock()
        self.processor.apply_chat_template.return_value = "rendered image prompt"
        self.processor.return_value = {"input_ids": torch.tensor([[11, 12, 13]]), "pixel_values": torch.ones(1)}
        self.processor.batch_decode.return_value = ["new caption only"]
        self.model = Mock()
        self.model.generate.return_value = torch.tensor([[11, 12, 13, 21, 22]])
        self.processor_loader = Mock(return_value=self.processor)
        self.model_loader = Mock(return_value=self.model)
        transformers = types.ModuleType("transformers")
        transformers.AutoProcessor = types.SimpleNamespace(from_pretrained=self.processor_loader)
        transformers.AutoModelForImageTextToText = types.SimpleNamespace(from_pretrained=self.model_loader)
        seam = patch.dict(sys.modules, {"transformers": transformers})
        seam.start()
        self.addCleanup(seam.stop)

    def test_prompt_matches_saved_maintenance_trial(self):
        manifest_path = (
            ROOT
            / "Testing"
            / "Outputs"
            / "smolvlm2_maintenance_prompt_20261123T015400Z"
            / "manifest.json"
        )
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        self.assertEqual(self.backend.PROMPT, manifest["new_prompt"])

    def test_pil_image_prompt_and_completion_only_decode(self):
        image = Image.new("RGB", (4, 3))
        self.assertEqual(self.backend.generate_caption(image), "new caption only")
        messages = self.processor.apply_chat_template.call_args.args[0]
        self.assertEqual(messages, [{"role": "user", "content": [
            {"type": "image"}, {"type": "text", "text": self.backend.PROMPT}
        ]}])
        self.processor.apply_chat_template.assert_called_once_with(messages, add_generation_prompt=True, tokenize=False)
        self.processor.assert_called_once_with(text="rendered image prompt", images=[image], return_tensors="pt")
        decoded = self.processor.batch_decode.call_args
        self.assertTrue(self.torch.equal(decoded.args[0], self.torch.tensor([[21, 22]])))
        self.assertEqual(decoded.kwargs, {"skip_special_tokens": True})

    def test_cpu_float32_eager_eval_and_pinned_cached_load(self):
        image = Image.new("RGB", (4, 3))
        self.backend.generate_caption(image)
        self.backend.generate_caption(image)
        self.processor_loader.assert_called_once_with(self.backend.MODEL_NAME, revision=self.backend.MODEL_REVISION)
        self.model_loader.assert_called_once_with(
            self.backend.MODEL_NAME, revision=self.backend.MODEL_REVISION,
            dtype=self.torch.float32, attn_implementation="eager"
        )
        self.model.to.assert_called_once_with("cpu")
        self.model.eval.assert_called_once_with()
        self.assertEqual(self.model.generate.call_count, 2)
        for key, value in self.backend.GENERATION_SETTINGS.items():
            self.assertEqual(self.model.generate.call_args.kwargs[key], value)

    def test_generate_disables_gradients(self):
        observed = []

        def generate(**inputs):
            observed.append(self.torch.is_grad_enabled())
            return self.torch.tensor([[11, 12, 13, 21]])

        self.model.generate.side_effect = generate
        self.backend.generate_caption(Image.new("RGB", (4, 3)))
        self.assertEqual(observed, [False])

    def test_failed_initialization_can_be_retried(self):
        self.model_loader.side_effect = OSError("offline")
        with self.assertRaises(OSError):
            self.backend.generate_caption(Image.new("RGB", (4, 3)))
        self.model_loader.side_effect = None
        self.assertEqual(self.backend.generate_caption(Image.new("RGB", (4, 3))), "new caption only")

    def test_import_does_not_import_torch_transformers_or_load_weights(self):
        code = "import sys; import main; import smolvlm_backend; assert 'torch' not in sys.modules; assert 'transformers' not in sys.modules"
        completed = subprocess.run([sys.executable, "-c", code], cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(completed.returncode, 0, completed.stderr)


if __name__ == "__main__":
    unittest.main()

import importlib.util
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from PIL import Image


MODULE_PATH = Path(__file__).resolve().parents[1] / "main.py"


class StubProcessor:
    def __init__(self, caption="a test caption"):
        self.caption = caption
        self.images = []

    def __call__(self, image, return_tensors):
        self.images.append(image.copy())
        return {"image": image}

    def decode(self, output, skip_special_tokens):
        return self.caption


class StubModel:
    def __init__(self):
        self.generate = Mock(return_value=["tokens"])


class VisionModuleTests(unittest.TestCase):
    def setUp(self):
        self.module_index = 0
        self.processor = StubProcessor()
        self.model = StubModel()
        self.processor_loader = Mock(return_value=self.processor)
        self.model_loader = Mock(return_value=self.model)
        self.transformers = types.ModuleType("transformers")
        self.transformers.BlipProcessor = types.SimpleNamespace(
            from_pretrained=self.processor_loader
        )
        self.transformers.BlipForConditionalGeneration = types.SimpleNamespace(
            from_pretrained=self.model_loader
        )
        self.transformers_patch = patch.dict(
            sys.modules, {"transformers": self.transformers}
        )
        self.transformers_patch.start()
        self.addCleanup(self.transformers_patch.stop)

    def load_module(self):
        self.module_index += 1
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.import_directory = Path(directory.name)
        previous_directory = Path.cwd()
        try:
            import os

            os.chdir(directory.name)
            with patch(
                "PIL.Image.open", return_value=Image.new("RGB", (4, 3))
            ) as image_open, patch("builtins.open", wraps=open) as file_open:
                spec = importlib.util.spec_from_file_location(
                    f"vision_main_{id(self)}_{self.module_index}", MODULE_PATH
                )
                module = importlib.util.module_from_spec(spec)
                sys.modules[spec.name] = module
                self.addCleanup(sys.modules.pop, spec.name, None)
                spec.loader.exec_module(module)
                self.import_image_open = image_open
                self.import_file_open = file_open
        finally:
            os.chdir(previous_directory)
        return module

    def save_image(self, path, mode="RGB", size=(4, 3), color=None):
        if color is None:
            color = {
                "RGB": (1, 2, 3),
                "RGBA": (10, 20, 30, 0),
                "L": 128,
            }[mode]
        Image.new(mode, size, color).save(path)

    def test_import_has_no_model_or_demo_side_effects(self):
        module = self.load_module()
        self.processor_loader.assert_not_called()
        self.model_loader.assert_not_called()
        self.model.generate.assert_not_called()
        self.import_image_open.assert_not_called()
        self.assertFalse((self.import_directory / "result.json").exists())
        self.assertTrue(callable(module.generate_description))
        self.assertFalse(
            any(
                call.args and call.args[0] == "result.json"
                for call in self.import_file_open.call_args_list
            )
        )

    def test_success_shape_keeps_description_and_diagnostics_separate(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            image_path = Path(directory) / "sample.png"
            self.save_image(image_path)
            result = module.generate_description(
                image_path, caption_generator=lambda image: "Graffiti on a wall"
            )

        self.assertEqual(
            result,
            {
                "vlm": {"description": "Graffiti on a wall"},
                "diagnostics": {
                    "model": module.MODEL_NAME,
                    "model_revision": module.MODEL_REVISION,
                    "image_width": 4,
                    "image_height": 3,
                    "generation_settings": module.GENERATION_SETTINGS.copy(),
                },
            },
        )

    def test_missing_and_corrupt_images_raise_typed_failure(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            missing_path = Path(directory) / "missing.png"
            corrupt_path = Path(directory) / "corrupt.png"
            corrupt_path.write_bytes(b"not an image")

            for image_path in (missing_path, corrupt_path):
                with self.subTest(image_path=image_path):
                    with self.assertRaises(module.DescriptionGenerationError):
                        module.generate_description(
                            image_path, caption_generator=lambda image: "unused"
                        )

    def test_model_loading_and_generation_failures_raise_typed_failure(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            image_path = Path(directory) / "sample.png"
            self.save_image(image_path)

            self.processor_loader.side_effect = RuntimeError("load failed")
            with self.assertRaises(module.DescriptionGenerationError):
                module.generate_description(image_path)

            self.processor_loader.side_effect = None
            self.processor_loader.return_value = self.processor
            self.model.generate.side_effect = RuntimeError("generation failed")
            module = self.load_module()
            with self.assertRaises(module.DescriptionGenerationError):
                module.generate_description(image_path)

    def test_empty_and_whitespace_captions_are_rejected(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            image_path = Path(directory) / "sample.png"
            self.save_image(image_path)
            for caption in ("", " \t\n "):
                with self.subTest(caption=caption):
                    with self.assertRaises(module.DescriptionGenerationError):
                        module.generate_description(
                            image_path, caption_generator=lambda image: caption
                        )

    def test_successful_caption_is_trimmed_for_editable_description(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            image_path = Path(directory) / "sample.png"
            self.save_image(image_path)
            result = module.generate_description(
                image_path,
                caption_generator=lambda image: "  graffiti on a brick wall  ",
            )

        self.assertEqual(
            result["vlm"]["description"],
            "graffiti on a brick wall",
        )

    def test_exif_orientation_and_grayscale_rgba_inputs_are_normalized(self):
        module = self.load_module()
        observed = []

        def capture(image):
            observed.append((image.size, image.mode, image.getpixel((0, 0))))
            return "visible surface"

        with tempfile.TemporaryDirectory() as directory:
            directory_path = Path(directory)
            rotated_path = directory_path / "rotated.jpg"
            exif = Image.Exif()
            exif[274] = 6
            Image.new("RGB", (2, 3), (4, 5, 6)).save(
                rotated_path, exif=exif
            )
            grayscale_path = directory_path / "gray.png"
            rgba_path = directory_path / "alpha.png"
            self.save_image(grayscale_path, mode="L")
            self.save_image(rgba_path, mode="RGBA")

            for image_path in (rotated_path, grayscale_path, rgba_path):
                module.generate_description(image_path, caption_generator=capture)

        self.assertEqual(observed[0][0:2], ((3, 2), "RGB"))
        self.assertEqual(observed[1][1:], ("RGB", (128, 128, 128)))
        self.assertEqual(observed[2][1:], ("RGB", (10, 20, 30)))

    def test_repeated_calls_reuse_processor_and_model(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            image_path = Path(directory) / "sample.png"
            self.save_image(image_path)
            module.generate_description(image_path)
            module.generate_description(image_path)

        self.processor_loader.assert_called_once()
        self.model_loader.assert_called_once()
        self.processor_loader.assert_called_once_with(
            module.MODEL_NAME, revision=module.MODEL_REVISION
        )
        self.model_loader.assert_called_once_with(
            module.MODEL_NAME, revision=module.MODEL_REVISION
        )
        self.model.generate.assert_called()
        self.assertEqual(self.model.generate.call_count, 2)
        generation_arguments = self.model.generate.call_args.kwargs
        for setting, value in module.GENERATION_SETTINGS.items():
            self.assertEqual(generation_arguments[setting], value)

    def test_demo_runs_explicitly_and_does_not_write_on_failure(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            output_path = Path(directory) / "result.json"
            with patch.object(
                module,
                "generate_description",
                side_effect=module.DescriptionGenerationError("caption failed"),
            ), patch("sys.stderr"):
                status = module.main(
                    ["unused-image.png", "--output", str(output_path)]
                )

        self.assertEqual(status, 1)
        self.assertFalse(output_path.exists())

    def test_demo_does_not_report_success_when_output_cannot_be_saved(self):
        module = self.load_module()
        with tempfile.TemporaryDirectory() as directory:
            output_path = Path(directory) / "missing" / "result.json"
            with patch.object(
                module,
                "generate_description",
                return_value={
                    "vlm": {"description": "Graffiti on a wall"},
                    "diagnostics": {},
                },
            ), patch("sys.stderr") as stderr:
                status = module.main(
                    ["unused-image.png", "--output", str(output_path)]
                )

        self.assertEqual(status, 1)
        self.assertFalse(output_path.exists())
        self.assertTrue(stderr.write.called)


if __name__ == "__main__":
    unittest.main()

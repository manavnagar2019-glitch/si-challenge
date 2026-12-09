import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

from . import backend, evaluate_images


class GeminiImageEvaluationTests(unittest.TestCase):
    def test_default_case_catalog_covers_every_project_image(self):
        cases = evaluate_images.discover_cases(evaluate_images.DEFAULT_IMAGES_DIR)
        catalog_paths = {relative_path.as_posix() for _, relative_path, _ in cases}
        image_paths = {
            path.relative_to(evaluate_images.DEFAULT_IMAGES_DIR).as_posix()
            for path in evaluate_images.DEFAULT_IMAGES_DIR.rglob("*")
            if path.is_file() and path.suffix.lower() in evaluate_images.IMAGE_EXTENSIONS
        }

        self.assertEqual(len(cases), 13)
        self.assertEqual(catalog_paths, image_paths)

    def test_evaluate_case_passes_category_and_records_result(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            images_dir = Path(temporary_directory)
            image_path = images_dir / "litter" / "fixture.jpg"
            image_path.parent.mkdir()
            Image.new("RGB", (4, 3)).save(image_path)
            with patch(
                "gemini_feature.evaluate_images.generate_caption_with_model",
                return_value=("Litter on dirt.", backend.MODEL_NAME, {"total": 5}, 12.5),
            ) as generate_caption:
                result = evaluate_images.evaluate_case(
                    "litter_fixture", image_path, "litter", images_dir
                )

        generate_caption.assert_called_once()
        self.assertEqual(generate_caption.call_args.args[1], "litter")
        self.assertEqual(result["vlm"]["description"], "Litter on dirt.")
        self.assertEqual(result["diagnostics"]["selected_category"], "litter")
        self.assertEqual(
            result["diagnostics"]["evaluation"]["original_image"],
            "litter/fixture.jpg",
        )

    def test_discovery_rejects_unknown_category_folder(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            images_dir = Path(temporary_directory)
            unknown_folder = images_dir / "misc"
            unknown_folder.mkdir()
            Image.new("RGB", (4, 3)).save(unknown_folder / "fixture.jpg")
            with self.assertRaisesRegex(
                ValueError, "Unsupported image category folder"
            ):
                evaluate_images.discover_cases(images_dir)


if __name__ == "__main__":
    unittest.main()
import argparse
import json
import sys
import threading
from os import PathLike
from pathlib import Path
from typing import Any, Callable, Mapping, Protocol
from PIL import Image, ImageOps


MODEL_NAME = "Salesforce/blip-image-captioning-base"
MODEL_REVISION = "82a37760796d32b1411fe092ab5d4e227313294b"
GENERATION_SETTINGS = {
    "max_length": 50,
    "min_length": 10,
    "num_beams": 5,
}


class DescriptionGenerationError(RuntimeError):
    """Raised when an image description cannot be generated."""


class BlipProcessor(Protocol):
    def __call__(
        self, image: Image.Image, *, return_tensors: str
    ) -> Mapping[str, Any]: ...

    def decode(self, output: Any, *, skip_special_tokens: bool) -> str: ...


class CaptionModel(Protocol):
    def generate(self, **inputs: Any) -> Any: ...


_processor: BlipProcessor | None = None
_model: CaptionModel | None = None
_model_lock = threading.Lock()


def _load_model() -> tuple[BlipProcessor, CaptionModel]:
    global _processor, _model

    if _processor is not None and _model is not None:
        processor = _processor
        model = _model
        if processor is None or model is None:
            raise DescriptionGenerationError("BLIP model initialization did not finish.")
        return processor, model

    with _model_lock:
        if _processor is None or _model is None:
            try:
                from transformers import (
                    BlipForConditionalGeneration,
                    BlipProcessor as TransformersBlipProcessor,
                )

                processor = TransformersBlipProcessor.from_pretrained(
                    MODEL_NAME, revision=MODEL_REVISION
                )
                model = BlipForConditionalGeneration.from_pretrained(
                    MODEL_NAME, revision=MODEL_REVISION
                )
            except Exception as exc:
                raise DescriptionGenerationError(
                    f"Unable to initialize BLIP {MODEL_NAME}@{MODEL_REVISION}: {exc}"
                ) from exc

            _processor = processor
            _model = model

    return _processor, _model


def generate_blip_caption(image: Image.Image) -> str:
    """Generate one caption using the pinned BLIP checkpoint."""
    try:
        processor, model = _load_model()
        inputs = processor(image, return_tensors="pt")
        output = model.generate(**inputs, **GENERATION_SETTINGS)
        return processor.decode(output[0], skip_special_tokens=True)
    except DescriptionGenerationError:
        raise
    except Exception as exc:
        raise DescriptionGenerationError(
            f"BLIP caption generation failed: {exc}"
        ) from exc


def generate_description(
    image_path: str | PathLike[str],
    *,
    caption_generator: Callable[[Image.Image], str] | None = None,
    backend: str = "blip",
) -> dict[str, Any]:
    """Return one editable description and diagnostics for an image.

    Operational failures raise DescriptionGenerationError. Diagnostics report
    the dimensions after EXIF orientation has been applied.
    """
    if backend not in ("blip", "smolvlm2"):
        raise DescriptionGenerationError(f"Unknown caption backend: {backend!r}")
    try:
        with Image.open(image_path) as source:
            image = ImageOps.exif_transpose(source).convert("RGB")
            image.load()
    except (OSError, ValueError, TypeError, Image.DecompressionBombError) as exc:
        raise DescriptionGenerationError(
            f"Unable to open a supported image at {image_path!s}: {exc}"
        ) from exc

    model_name, model_revision = MODEL_NAME, MODEL_REVISION
    settings = GENERATION_SETTINGS.copy()
    try:
        generate_caption = caption_generator
        if backend == "smolvlm2":
            if generate_caption is None:
                import smolvlm_backend

                generate_caption = smolvlm_backend.generate_caption
                model_name = smolvlm_backend.MODEL_NAME
                model_revision = smolvlm_backend.MODEL_REVISION
                settings = smolvlm_backend.GENERATION_SETTINGS.copy()
            else:
                model_name, model_revision = "injected caption_generator", None
                settings = {}
        elif generate_caption is None:
            generate_caption = generate_blip_caption
        caption = generate_caption(image)
    except DescriptionGenerationError:
        raise
    except Exception as exc:
        raise DescriptionGenerationError(
            f"{backend} caption generation failed: {exc}"
        ) from exc

    if not isinstance(caption, str) or not caption.strip():
        raise DescriptionGenerationError(
            "The model returned an empty description."
        )

    return {
        "vlm": {"description": caption.strip()},
        "diagnostics": {
            "model": model_name,
            "model_revision": model_revision,
            "image_width": image.width,
            "image_height": image.height,
            "generation_settings": settings,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Generate an editable description for one image."
    )
    parser.add_argument(
    "image_path",
    type=Path,
    help="image to describe",
)
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("result.json"),
        help="write the successful result as JSON (default: result.json)",
    )
    parser.add_argument(
        "--model", choices=("blip", "smolvlm2"), default="blip",
        help="caption backend (default: blip); smolvlm2 is an opt-in CPU trial",
    )
    arguments = parser.parse_args(argv)

    try:
        result = generate_description(arguments.image_path, backend=arguments.model)
    except DescriptionGenerationError as exc:
        print(f"Description generation failed: {exc}", file=sys.stderr)
        return 1

    try:
        with arguments.output.open("w", encoding="utf-8") as output_file:
            json.dump(result, output_file, indent=2)
            output_file.write("\n")
    except (OSError, TypeError, ValueError) as exc:
        print(f"Unable to save result to {arguments.output}: {exc}", file=sys.stderr)
        return 1

    print(result["vlm"]["description"])
    print(f"Result saved to {arguments.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
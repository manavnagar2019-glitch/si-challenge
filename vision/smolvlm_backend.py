"""Opt-in Python image-caption trial. Importing this module loads no weights."""
from functools import lru_cache

MODEL_NAME = "HuggingFaceTB/SmolVLM2-500M-Video-Instruct"
MODEL_REVISION = "4cde9d208e19519c36917aa170fffc7e381aa0ad"
PROMPT = (
    "Describe the visible markings and the surface they are on in one short "
    "sentence for a maintenance report. Do not transcribe or guess any letters, "
    "words, names, or numbers. Avoid details you cannot clearly see. If the "
    "image is too unclear to describe, say so."
)
GENERATION_SETTINGS = {"max_new_tokens": 64, "do_sample": False}


@lru_cache(maxsize=1)
def _load_model():
    import torch
    from transformers import AutoModelForImageTextToText, AutoProcessor

    processor = AutoProcessor.from_pretrained(MODEL_NAME, revision=MODEL_REVISION)
    model = AutoModelForImageTextToText.from_pretrained(
        MODEL_NAME, revision=MODEL_REVISION,
        dtype=torch.float32, attn_implementation="eager",
    )
    model.to("cpu")
    model.eval()
    return processor, model


def generate_caption(image):
    """Caption one normalized PIL image on CPU; caller handles typed errors."""
    import torch

    processor, model = _load_model()
    messages = [{"role": "user", "content": [
        {"type": "image"}, {"type": "text", "text": PROMPT},
    ]}]
    prompt = processor.apply_chat_template(
        messages, add_generation_prompt=True, tokenize=False,
    )
    inputs = processor(text=prompt, images=[image], return_tensors="pt")
    with torch.inference_mode():
        generated = model.generate(**inputs, **GENERATION_SETTINGS)
    completion = generated[:, inputs["input_ids"].shape[1]:]
    return processor.batch_decode(completion, skip_special_tokens=True)[0]

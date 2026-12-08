"""Google Gemini adapter: classify a photo as graffiti or litter and describe it."""
import base64
import io
import json
import math
import os
import random
import re
import time
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from PIL import Image


MODEL_NAME = "gemini-3.8-flash"
FALLBACK_MODEL_NAME = "gemini-3.5-flash-lite"
MODEL_REVISION = None
API_BASE_URL = "https://generativelanguage.googleapis.com/v1beta/models/"
API_URL = f"{API_BASE_URL}{MODEL_NAME}:generateContent"
API_TIMEOUT_SECONDS = 120
API_MAX_ATTEMPTS = 3
API_RETRY_BASE_SECONDS = 1.0
API_RETRY_MAX_DELAY_SECONDS = 60.0
GENERATION_SETTINGS = {
    "temperature": 0.2,
    "maxOutputTokens": 256,
    "responseMimeType": "application/json",
}
CATEGORIES = ("graffiti", "litter", "neither", "uncertain")
PROMPT = (
    "You help people report problems to the City of Knoxville. Look at the "
    "photo and classify it as exactly one of: \"graffiti\" (paint, tags or "
    "markings on a surface), \"litter\" (trash, debris or an overflowing, "
    "damaged or missing trash barrel), \"neither\", or \"uncertain\" if the "
    "image is too unclear to tell. Then describe the visible markings or trash "
    "and the surface or place they are on in one short sentence for a "
    "maintenance report. Include clearly legible words exactly as they appear. "
    "If no words are visible, say so only when the image is clear enough to "
    "tell. If text is partly legible or unclear, say so and include only "
    "readable portions; never guess or complete missing letters, words, names, "
    "or numbers. Describe only details directly visible in the image; do not "
    "invent objects, quantities, owners, context, or locations. Answer only "
    "with JSON: {\"category\": \"graffiti|litter|neither|uncertain\", "
    "\"description\": \"...\"}"
)


class GeminiAPIError(RuntimeError):
    """Raised when Gemini cannot return a usable image description."""


class _GeminiHTTPError(GeminiAPIError):
    def __init__(self, status: int, response_body: str):
        self.status = status
        self.response_body = response_body
        super().__init__(f"Gemini API returned HTTP {status}.")


def _retry_delay_from_body(response_body: str) -> float | None:
    try:
        body = json.loads(response_body)
    except (json.JSONDecodeError, TypeError):
        return None
    if not isinstance(body, dict):
        return None

    api_error = body.get("error")
    if not isinstance(api_error, dict):
        return None
    for detail in api_error.get("details", []):
        if not isinstance(detail, dict):
            continue
        detail_type = detail.get("@type")
        if not isinstance(detail_type, str) or not detail_type.endswith("RetryInfo"):
            continue
        retry_delay = detail.get("retryDelay")
        if isinstance(retry_delay, str) and retry_delay.endswith("s"):
            try:
                delay = float(retry_delay[:-1])
            except ValueError:
                continue
            if math.isfinite(delay) and delay >= 0.0:
                return delay

    message = api_error.get("message", "")
    if isinstance(message, str):
        match = re.search(r"\bretry in ([0-9]+(?:\.[0-9]+)?)s\b", message, re.IGNORECASE)
        if match:
            delay = float(match.group(1))
            if math.isfinite(delay):
                return delay
    return None


def _retry_delay_seconds(
    error: HTTPError, attempt: int, response_body: str = ""
) -> float | None:
    retry_after = error.headers.get("Retry-After") if error.headers else None
    if retry_after:
        try:
            delay = float(retry_after)
        except ValueError:
            try:
                retry_at = parsedate_to_datetime(retry_after)
            except (TypeError, ValueError, OverflowError):
                retry_at = None
            if retry_at is not None:
                if retry_at.tzinfo is None:
                    retry_at = retry_at.replace(tzinfo=timezone.utc)
                delay = max(
                    0.0,
                    (retry_at - datetime.now(timezone.utc)).total_seconds(),
                )
            else:
                delay = None

        if delay is not None and math.isfinite(delay):
            if 0.0 <= delay <= API_RETRY_MAX_DELAY_SECONDS:
                return delay
            return None

    if error.code == 429:
        delay = _retry_delay_from_body(response_body)
        if delay is not None:
            if delay <= API_RETRY_MAX_DELAY_SECONDS:
                return delay
            return None

    maximum_delay = min(
        API_RETRY_BASE_SECONDS * (2 ** (attempt - 1)),
        API_RETRY_MAX_DELAY_SECONDS,
    )
    return random.uniform(0.0, maximum_delay)


def _generate_caption_for_model(
    request_body: dict, api_key: str, model_name: str
) -> str:
    request = Request(
        f"{API_BASE_URL}{model_name}:generateContent",
        data=json.dumps(request_body).encode("utf-8"),
        headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
        method="POST",
    )
    for attempt in range(1, API_MAX_ATTEMPTS + 1):
        try:
            with urlopen(request, timeout=API_TIMEOUT_SECONDS) as response:
                result = json.loads(response.read())
            break
        except HTTPError as exc:
            response_body = exc.read().decode("utf-8", errors="replace")
            if exc.code in (429, 503) and attempt < API_MAX_ATTEMPTS:
                delay = _retry_delay_seconds(exc, attempt, response_body)
                if delay is not None:
                    time.sleep(delay)
                    continue
            raise _GeminiHTTPError(exc.code, response_body) from exc
        except URLError as exc:
            raise GeminiAPIError("Unable to reach the Gemini API.") from exc
        except (json.JSONDecodeError, UnicodeDecodeError) as exc:
            raise GeminiAPIError("Gemini API returned invalid JSON.") from exc

    if not isinstance(result, dict):
        raise GeminiAPIError("Gemini API returned an invalid response.")
    candidates = result.get("candidates")
    if not isinstance(candidates, list) or not candidates:
        raise GeminiAPIError("Gemini API returned no caption candidates.")
    candidate = candidates[0]
    if not isinstance(candidate, dict):
        raise GeminiAPIError("Gemini API returned an invalid caption candidate.")
    content = candidate.get("content", {})
    parts = content.get("parts", []) if isinstance(content, dict) else []
    caption = " ".join(
        part["text"].strip()
        for part in parts
        if isinstance(part, dict)
        and isinstance(part.get("text"), str)
        and part["text"].strip()
    )
    if not caption:
        raise GeminiAPIError("Gemini API returned an empty caption.")
    return caption


ENV_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".env")


def load_api_key(env_file: str | None = None) -> str:
    """Return GEMINI_API_KEY from the environment, else from vision/.env.

    vision/.env is git-ignored. It holds one line: GEMINI_API_KEY=your-key
    """
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if api_key:
        return api_key
    try:
        with open(env_file or ENV_FILE, encoding="utf-8") as handle:
            for line in handle:
                name, _, value = line.strip().partition("=")
                if name.strip() == "GEMINI_API_KEY":
                    return value.strip().strip('"').strip("'")
    except OSError:
        pass
    return ""


def generate_caption_with_model(image: Image.Image) -> tuple[str, str]:
    """Generate a caption, falling back after retryable primary-model errors."""
    api_key = load_api_key()
    if not api_key:
        raise GeminiAPIError(
            "GEMINI_API_KEY is not set (export it, or put it in vision/.env)."
        )

    image_buffer = io.BytesIO()
    image.save(image_buffer, format="JPEG", quality=90)
    image_data = base64.b64encode(image_buffer.getvalue()).decode("ascii")
    request_body = {
        "contents": [
            {
                "parts": [
                    {"text": PROMPT},
                    {
                        "inline_data": {
                            "mime_type": "image/jpeg",
                            "data": image_data,
                        }
                    },
                ]
            }
        ],
        "generationConfig": GENERATION_SETTINGS,
    }

    for model_name in (MODEL_NAME, FALLBACK_MODEL_NAME):
        try:
            caption = _generate_caption_for_model(request_body, api_key, model_name)
        except _GeminiHTTPError as exc:
            if model_name == MODEL_NAME and exc.status in (429, 503):
                continue
            print("HTTP Status:", exc.status)
            print("Response Body:")
            print(exc.response_body)
            raise GeminiAPIError(str(exc)) from exc
        return caption, model_name

    raise GeminiAPIError("Gemini primary and fallback models are unavailable.")


def generate_caption(image: Image.Image) -> str:
    """Return a caption while preserving the original string-only interface."""
    caption, _ = generate_caption_with_model(image)
    return caption

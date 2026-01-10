"""Image analysis using AI vision APIs."""

import base64
import time
from pathlib import Path

import google.generativeai as genai
from PIL import Image


PROMPT = """Look at this screenshot and provide a short, descriptive filename for it.

Rules:
- Use lowercase letters, numbers, and hyphens only
- Maximum 5 words
- Be specific about the content (e.g., "slack-chat-with-john", "vscode-python-error", "chrome-github-repo")
- Do not include file extension
- Do not include quotes or extra text, just the filename

Respond with ONLY the filename, nothing else."""


class GeminiAnalyzer:
    """Analyzes images using Google Gemini's vision capabilities."""

    def __init__(self, api_key: str):
        genai.configure(api_key=api_key)
        self.model = genai.GenerativeModel("gemini-2.0-flash")

    def analyze(self, image_path: Path, max_retries: int = 3) -> str:
        """Analyze an image and return a descriptive filename."""
        image = Image.open(image_path)

        for attempt in range(max_retries):
            try:
                response = self.model.generate_content([PROMPT, image])
                return response.text.strip()
            except Exception as e:
                if "429" in str(e) or "quota" in str(e).lower():
                    # Rate limited - wait and retry
                    if attempt < max_retries - 1:
                        time.sleep(4)  # Wait 4 seconds for rate limit
                    else:
                        raise RuntimeError(f"Rate limited: {e}")
                elif attempt < max_retries - 1:
                    time.sleep(1)
                else:
                    raise RuntimeError(f"Failed to analyze image: {e}")


class ClaudeAnalyzer:
    """Analyzes images using Claude's vision capabilities."""

    def __init__(self, api_key: str):
        import anthropic
        self.client = anthropic.Anthropic(api_key=api_key)

    def analyze(self, image_path: Path, max_retries: int = 3) -> str:
        """Analyze an image and return a descriptive filename."""
        import anthropic

        image_data = self._encode_image(image_path)
        media_type = self._get_media_type(image_path)

        for attempt in range(max_retries):
            try:
                message = self.client.messages.create(
                    model="claude-sonnet-4-20250514",
                    max_tokens=100,
                    messages=[
                        {
                            "role": "user",
                            "content": [
                                {
                                    "type": "image",
                                    "source": {
                                        "type": "base64",
                                        "media_type": media_type,
                                        "data": image_data,
                                    },
                                },
                                {"type": "text", "text": PROMPT},
                            ],
                        }
                    ],
                )
                return message.content[0].text.strip()
            except anthropic.RateLimitError:
                if attempt < max_retries - 1:
                    time.sleep(2 ** attempt)
                else:
                    raise
            except anthropic.APIError as e:
                if attempt < max_retries - 1:
                    time.sleep(1)
                else:
                    raise RuntimeError(f"Failed to analyze image: {e}")

    def _encode_image(self, image_path: Path) -> str:
        """Encode image to base64."""
        with open(image_path, "rb") as f:
            return base64.standard_b64encode(f.read()).decode("utf-8")

    def _get_media_type(self, image_path: Path) -> str:
        """Get the media type for an image."""
        suffix = image_path.suffix.lower()
        media_types = {
            ".png": "image/png",
            ".jpg": "image/jpeg",
            ".jpeg": "image/jpeg",
            ".gif": "image/gif",
            ".webp": "image/webp",
        }
        return media_types.get(suffix, "image/png")


def create_analyzer(config: dict):
    """Create the appropriate analyzer based on config."""
    if config.get("gemini_api_key"):
        return GeminiAnalyzer(config["gemini_api_key"])
    elif config.get("api_key"):
        return ClaudeAnalyzer(config["api_key"])
    else:
        raise ValueError("No API key configured. Set GEMINI_API_KEY or ANTHROPIC_API_KEY.")

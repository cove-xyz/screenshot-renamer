"""Configuration handling for screenshot renamer."""

import os
from pathlib import Path
from dotenv import load_dotenv


def load_config() -> dict:
    """Load configuration from environment variables."""
    load_dotenv()

    return {
        "gemini_api_key": os.getenv("GEMINI_API_KEY"),
        "api_key": os.getenv("ANTHROPIC_API_KEY"),
        "watch_folder": Path(os.getenv("WATCH_FOLDER", "~/Desktop")).expanduser(),
        "max_filename_length": int(os.getenv("MAX_FILENAME_LENGTH", "50")),
        "include_date": os.getenv("INCLUDE_DATE", "true").lower() == "true",
        "image_extensions": {".png", ".jpg", ".jpeg", ".gif", ".webp"},
    }


def validate_config(config: dict) -> None:
    """Validate the configuration, raising errors if invalid."""
    if not config["gemini_api_key"] and not config["api_key"]:
        raise ValueError(
            "No API key configured. Set GEMINI_API_KEY or ANTHROPIC_API_KEY "
            "in your .env file or environment."
        )

    if not config["watch_folder"].exists():
        raise ValueError(f"Watch folder does not exist: {config['watch_folder']}")

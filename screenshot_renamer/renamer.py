"""Filename generation and sanitization."""

import re
from datetime import date
from pathlib import Path


def sanitize_filename(name: str, max_length: int = 50) -> str:
    """Sanitize a string to be a valid filename."""
    # Convert to lowercase and replace spaces with hyphens
    name = name.lower().strip()
    name = re.sub(r"\s+", "-", name)

    # Remove any characters that aren't alphanumeric or hyphens
    name = re.sub(r"[^a-z0-9\-]", "", name)

    # Collapse multiple hyphens
    name = re.sub(r"-+", "-", name)

    # Remove leading/trailing hyphens
    name = name.strip("-")

    # Truncate to max length
    if len(name) > max_length:
        name = name[:max_length].rstrip("-")

    return name or "screenshot"


def generate_filename(
    description: str,
    extension: str,
    directory: Path,
    include_date: bool = True,
    max_length: int = 50,
) -> str:
    """Generate a unique filename from a description."""
    base_name = sanitize_filename(description, max_length)

    if include_date:
        date_str = date.today().isoformat()
        base_name = f"{base_name}-{date_str}"

    # Ensure unique filename
    filename = f"{base_name}{extension}"
    counter = 1

    while (directory / filename).exists():
        filename = f"{base_name}-{counter}{extension}"
        counter += 1

    return filename


def rename_file(original_path: Path, new_filename: str) -> Path:
    """Rename a file and return the new path."""
    new_path = original_path.parent / new_filename
    original_path.rename(new_path)
    return new_path

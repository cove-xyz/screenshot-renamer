#!/usr/bin/env python3
"""Screenshot Renamer - Automatically rename screenshots using AI vision."""

import argparse
import sys
from pathlib import Path

from screenshot_renamer.config import load_config, validate_config
from screenshot_renamer.analyzer import create_analyzer
from screenshot_renamer.renamer import generate_filename, rename_file
from screenshot_renamer.watcher import FolderWatcher


def process_screenshot(path: Path, analyzer, config: dict) -> bool:
    """Process a screenshot file. Returns True on success."""
    print(f"Processing: {path.name}")

    try:
        # Analyze the image
        print("  Analyzing content...")
        description = analyzer.analyze(path)
        print(f"  Description: {description}")

        # Generate new filename
        new_filename = generate_filename(
            description=description,
            extension=path.suffix,
            directory=path.parent,
            include_date=config["include_date"],
            max_length=config["max_filename_length"],
        )

        # Rename the file
        new_path = rename_file(path, new_filename)
        print(f"  Renamed to: {new_path.name}")
        return True
    except Exception as e:
        print(f"  Error: {e}")
        return False


def batch_process(config: dict, limit: int | None = None) -> None:
    """Process existing screenshots in batch, most recent first."""
    analyzer = create_analyzer(config)
    folder = config["watch_folder"]
    extensions = config["image_extensions"]

    # Get all image files sorted by modification time (most recent first)
    files = []
    for ext in extensions:
        files.extend(folder.glob(f"*{ext}"))
        files.extend(folder.glob(f"*{ext.upper()}"))

    # Filter to only files starting with "Screenshot" (unprocessed)
    files = [f for f in files if f.name.startswith("Screenshot")]

    # Sort by modification time, most recent first
    files.sort(key=lambda f: f.stat().st_mtime, reverse=True)

    if limit:
        files = files[:limit]

    total = len(files)
    if total == 0:
        print("No unprocessed screenshots found.")
        return

    print(f"Batch Processing Mode")
    print(f"=====================")
    print(f"Found {total} unprocessed screenshots")
    print(f"Processing most recent first...")
    print()

    success = 0
    failed = 0

    for i, path in enumerate(files, 1):
        print(f"[{i}/{total}] ", end="")
        if process_screenshot(path, analyzer, config):
            success += 1
        else:
            failed += 1
        print()

    print(f"Done! Processed {success} successfully, {failed} failed.")


def watch_mode(config: dict) -> None:
    """Run in watch mode, monitoring for new screenshots."""
    analyzer = create_analyzer(config)

    def callback(path: Path) -> None:
        print(f"New screenshot detected: {path.name}")
        process_screenshot(path, analyzer, config)

    watcher = FolderWatcher(
        folder=config["watch_folder"],
        extensions=config["image_extensions"],
        callback=callback,
    )

    print("Screenshot Renamer")
    print("==================")
    print(f"Watch folder: {config['watch_folder']}")
    print("Press Ctrl+C to stop\n")

    watcher.start()


def main():
    """Main entry point."""
    parser = argparse.ArgumentParser(description="Rename screenshots using AI vision")
    parser.add_argument(
        "--batch", "-b",
        action="store_true",
        help="Process existing screenshots instead of watching for new ones"
    )
    parser.add_argument(
        "--limit", "-n",
        type=int,
        default=None,
        help="Maximum number of screenshots to process in batch mode"
    )
    args = parser.parse_args()

    # Load and validate configuration
    config = load_config()
    validate_config(config)

    if args.batch:
        batch_process(config, args.limit)
    else:
        watch_mode(config)


if __name__ == "__main__":
    main()

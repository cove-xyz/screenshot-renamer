"""File system watcher for new screenshots."""

import time
from pathlib import Path
from typing import Callable

from watchdog.observers import Observer
from watchdog.events import FileSystemEventHandler, FileCreatedEvent, FileMovedEvent


class ScreenshotHandler(FileSystemEventHandler):
    """Handles new screenshot files."""

    def __init__(
        self,
        extensions: set[str],
        callback: Callable[[Path], None],
        debounce_seconds: float = 1.0,
    ):
        self.extensions = extensions
        self.callback = callback
        self.debounce_seconds = debounce_seconds
        self._pending: dict[str, float] = {}

    def on_created(self, event: FileCreatedEvent) -> None:
        """Handle file creation events."""
        if event.is_directory:
            return

        path = Path(event.src_path)

        # Check if it's an image file
        if path.suffix.lower() not in self.extensions:
            return

        # Skip hidden files and temporary files
        if path.name.startswith(".") or path.name.startswith("~"):
            return

        # Only process files starting with "Screenshot" (unprocessed)
        if not path.name.startswith("Screenshot"):
            return

        # Debounce: wait for file to finish writing
        self._pending[str(path)] = time.time()

    def on_moved(self, event: FileMovedEvent) -> None:
        """Handle file move events (macOS creates screenshots in temp then moves)."""
        if event.is_directory:
            return

        path = Path(event.dest_path)

        # Check if it's an image file
        if path.suffix.lower() not in self.extensions:
            return

        # Skip hidden files and temporary files
        if path.name.startswith(".") or path.name.startswith("~"):
            return

        # Only process files starting with "Screenshot" (unprocessed)
        if not path.name.startswith("Screenshot"):
            return

        # Debounce: wait for file to finish writing
        self._pending[str(path)] = time.time()

    def process_pending(self) -> None:
        """Process files that have finished writing."""
        now = time.time()
        to_process = []

        for path_str, created_time in list(self._pending.items()):
            if now - created_time >= self.debounce_seconds:
                path = Path(path_str)
                if path.exists():
                    to_process.append(path)
                del self._pending[path_str]

        for path in to_process:
            try:
                self.callback(path)
            except Exception as e:
                print(f"Error processing {path.name}: {e}")


class FolderWatcher:
    """Watches a folder for new screenshots."""

    def __init__(
        self,
        folder: Path,
        extensions: set[str],
        callback: Callable[[Path], None],
    ):
        self.folder = folder
        self.handler = ScreenshotHandler(extensions, callback)
        self.observer = Observer()

    def start(self) -> None:
        """Start watching the folder."""
        self.observer.schedule(self.handler, str(self.folder), recursive=False)
        self.observer.start()
        print(f"Watching {self.folder} for new screenshots...")

        try:
            while True:
                time.sleep(0.5)
                self.handler.process_pending()
        except KeyboardInterrupt:
            self.stop()

    def stop(self) -> None:
        """Stop watching the folder."""
        self.observer.stop()
        self.observer.join()
        print("\nStopped watching.")

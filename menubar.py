#!/usr/bin/env python3
"""Screenshot Renamer - Menu Bar App"""

import threading
import rumps
from AppKit import NSApplication, NSApplicationActivationPolicyAccessory

# Hide the Dock icon
NSApplication.sharedApplication().setActivationPolicy_(NSApplicationActivationPolicyAccessory)
from pathlib import Path

from screenshot_renamer.config import load_config, validate_config
from screenshot_renamer.analyzer import create_analyzer
from screenshot_renamer.renamer import generate_filename, rename_file
from screenshot_renamer.watcher import FolderWatcher


class ScreenshotRenamerApp(rumps.App):
    def __init__(self):
        super().__init__("📷", quit_button=None)

        self.config = load_config()
        validate_config(self.config)
        self.analyzer = create_analyzer(self.config)

        self.watcher = None
        self.watcher_thread = None

        self.menu = [
            rumps.MenuItem("Process Last 10", callback=self.process_last_10),
            None,  # Separator
            rumps.MenuItem("Start Watching", callback=self.toggle_watcher),
            None,  # Separator
            rumps.MenuItem("Quit", callback=self.quit_app),
        ]

    def process_screenshot(self, path: Path) -> bool:
        """Process a single screenshot."""
        try:
            description = self.analyzer.analyze(path)
            new_filename = generate_filename(
                description=description,
                extension=path.suffix,
                directory=path.parent,
                include_date=self.config["include_date"],
                max_length=self.config["max_filename_length"],
            )
            rename_file(path, new_filename)
            return True
        except Exception as e:
            print(f"Error processing {path.name}: {e}")
            return False

    def process_last_10(self, _):
        """Process the last 10 unprocessed screenshots."""
        rumps.notification(
            title="Screenshot Renamer",
            subtitle="Processing...",
            message="Processing last 10 screenshots"
        )

        folder = self.config["watch_folder"]
        extensions = self.config["image_extensions"]

        # Get all image files
        files = []
        for ext in extensions:
            files.extend(folder.glob(f"*{ext}"))
            files.extend(folder.glob(f"*{ext.upper()}"))

        # Filter to unprocessed (starting with "Screenshot")
        files = [f for f in files if f.name.startswith("Screenshot")]

        # Sort by modification time, most recent first
        files.sort(key=lambda f: f.stat().st_mtime, reverse=True)
        files = files[:10]

        if not files:
            rumps.notification(
                title="Screenshot Renamer",
                subtitle="Done",
                message="No unprocessed screenshots found"
            )
            return

        # Process in background thread
        def process():
            success = 0
            for path in files:
                if self.process_screenshot(path):
                    success += 1

            rumps.notification(
                title="Screenshot Renamer",
                subtitle="Done",
                message=f"Renamed {success}/{len(files)} screenshots"
            )

        threading.Thread(target=process, daemon=True).start()

    def toggle_watcher(self, sender):
        """Toggle the folder watcher on/off."""
        if self.watcher is None:
            # Start watching
            sender.title = "Stop Watching"
            self.title = "📷✓"

            def callback(path: Path):
                if self.process_screenshot(path):
                    rumps.notification(
                        title="Screenshot Renamed",
                        subtitle="",
                        message=path.name
                    )

            self.watcher = FolderWatcher(
                folder=self.config["watch_folder"],
                extensions=self.config["image_extensions"],
                callback=callback,
            )

            def run_watcher():
                self.watcher.observer.schedule(
                    self.watcher.handler,
                    str(self.watcher.folder),
                    recursive=False
                )
                self.watcher.observer.start()
                import time
                while self.watcher is not None:
                    time.sleep(0.5)
                    self.watcher.handler.process_pending()

            self.watcher_thread = threading.Thread(target=run_watcher, daemon=True)
            self.watcher_thread.start()

            rumps.notification(
                title="Screenshot Renamer",
                subtitle="Watching",
                message=f"Monitoring {self.config['watch_folder']}"
            )
        else:
            # Stop watching
            sender.title = "Start Watching"
            self.title = "📷"

            self.watcher.observer.stop()
            self.watcher = None

            rumps.notification(
                title="Screenshot Renamer",
                subtitle="Stopped",
                message="No longer watching for screenshots"
            )

    def quit_app(self, _):
        """Quit the application."""
        if self.watcher:
            self.watcher.observer.stop()
        rumps.quit_application()


if __name__ == "__main__":
    ScreenshotRenamerApp().run()

# Screenshot Renamer

A tiny macOS menu bar app that renames screenshots by what's in them.

`Screenshot 2026-06-24 at 9.19.14 AM.png` → `b2c2-vs-best-cex-gap-per-10k-2026-06-24.png`

Everything happens on your Mac. Vision reads the text, and Apple's on-device
model looks at the image itself. No API keys, no cost, nothing uploaded, so
it's safe for screenshots of balances, dashboards and private messages.

## What it does

- **Watches wherever macOS saves screenshots.** It reads the setting from the
  Screenshot app (⌘⇧5 → Options → Save to), so there's nothing to configure.
  If you change that setting, it follows.
- **Renames each new screenshot in about 2 seconds.** The name starts with the
  app or site, then the specific subject, then the day the screenshot was taken.
  The app that was frontmost when you took it is passed to the model as a hint.
- **Renames your backlog on request.** Use *Rename N Older Screenshots…* in the
  menu. It works newest first and you can stop at any time.
- **Lets you undo.** ⌘Z in the menu undoes the last rename, and every rename is
  written to a plain-text log (*Show Rename Log*) with the old and new paths.
- **Stays quiet.** There are no notifications. The menu bar icon shows a
  checkmark briefly after each rename, and the 5 most recent renames appear in
  the menu (click one to show it in Finder).

## Requirements

macOS 27 on Apple silicon with Apple Intelligence on. If Apple Intelligence is
off, it falls back to naming from the screenshot's text alone, and the menu
tells you so.

## Build and install

```bash
./build.sh install    # builds with the Command Line Tools, copies to ~/Applications, launches
```

The first launch registers it as a login item. You can toggle this with
*Open at Login*.

## Files

| | |
|---|---|
| `Sources/App.swift` | menu bar item and menu |
| `Sources/Renamer.swift` | folder watching, queue, renaming, log, undo |
| `Sources/Namer.swift` | OCR, on-device model prompt, filename cleanup |
| `~/Library/Application Support/Screenshot Renamer/renames.log` | `time  old-path  new-path`, tab-separated |
| `…/skipped.txt` | files it couldn't name, or that you un-renamed, so it won't retry them |

To point it at a different folder:
`defaults write xyz.cove.screenshot-renamer folder ~/Somewhere`. Undo it with
`defaults delete xyz.cove.screenshot-renamer folder`.

## History

v1 (Jan 2026) was a Python + rumps app that sent each screenshot to Gemini or
Claude. It broke when `gemini-2.0-flash` was retired. It also never started
watching on its own: you had to click *Start Watching* after every login. v2 is
a from-scratch native rewrite.

**Note:** the build is ad-hoc signed, so macOS treats each rebuild as a new
app. After `./build.sh install`, it asks again for access to the screenshots
folder (Desktop is protected). Until you allow it, the menu bar icon shows a
warning triangle.

## License

MIT. See [LICENSE](LICENSE).

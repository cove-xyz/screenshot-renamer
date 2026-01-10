# Screenshot Renamer

Automatically rename your screenshots based on their content using AI vision.

**Before:** `Screenshot 2026-01-10 at 9.00.23 AM.png`

**After:** `slack-conversation-with-john-2026-01-10.png`

## How It Works

When you take a screenshot, this tool:
1. Detects the new screenshot
2. Sends it to an AI vision model (Google Gemini or Claude)
3. Gets a short description of what's in the image
4. Renames the file automatically

## Requirements

- **macOS** (tested on macOS Sequoia)
- **Python 3.10+** (check with `python3 --version`)
- **Google Gemini API key** (free) or Anthropic Claude API key (paid)

## Option 1: Easy Setup with Claude Code

If you have [Claude Code](https://claude.ai/code) installed, you can set up everything with a single prompt:

```
Clone https://github.com/cove-xyz/screenshot-renamer, set it up with a
virtual environment, and help me configure it with my Gemini API key.
My screenshots are saved in ~/Desktop/Screenshots.
```

Claude Code will:
1. Clone the repository
2. Create the virtual environment
3. Install dependencies
4. Help you get a Gemini API key if needed
5. Create and configure the `.env` file
6. Run the app for you

This is the easiest way to get started if you're not comfortable with the command line.

## Option 2: Manual Setup

### Step 1: Download the Project

Open Terminal and run:

```bash
cd ~/Desktop
git clone https://github.com/cove-xyz/screenshot-renamer.git
cd screenshot-renamer
```

### Step 2: Set Up Python Environment

```bash
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### Step 3: Get a Free Gemini API Key

1. Go to [https://aistudio.google.com/apikey](https://aistudio.google.com/apikey)
2. Sign in with your Google account
3. Click "Create API Key"
4. Copy the key (starts with `AIza...`)

### Step 4: Configure the App

```bash
cp .env.example .env
```

Open the `.env` file in any text editor and add your API key:

```
GEMINI_API_KEY=AIzaSy...your-key-here...
```

This guide assumes your screenshots save to `~/Desktop/Screenshots`. To set this up on macOS:

1. Create the folder: `mkdir ~/Desktop/Screenshots`
2. Open **Screenshot.app** (press `Cmd+Shift+5`)
3. Click **Options** → under "Save to", select **Other Location...**
4. Choose the `Screenshots` folder on your Desktop

If your screenshots go somewhere else, update `WATCH_FOLDER` in the `.env` file:

```
WATCH_FOLDER=~/Desktop/Screenshots
```

### Step 5: Run the App

**Option A: Menu Bar App (Recommended)**

```bash
source venv/bin/activate
python menubar.py
```

Look for the 📷 camera icon in your menu bar. Click it to:
- **Process Last 10** — Rename your 10 most recent screenshots
- **Start Watching** — Auto-rename new screenshots as you take them
- **Quit** — Close the app

**Option B: Command Line**

```bash
source venv/bin/activate

# Watch for new screenshots (runs until you press Ctrl+C)
python main.py

# Process existing screenshots (most recent first)
python main.py --batch

# Process only the last 50 screenshots
python main.py --batch --limit 50
```

## Configuration Options

Edit the `.env` file to customize:

| Setting | Default | Description |
|---------|---------|-------------|
| `GEMINI_API_KEY` | — | Your Google Gemini API key (free tier available) |
| `ANTHROPIC_API_KEY` | — | Your Anthropic Claude API key (paid, used as fallback) |
| `WATCH_FOLDER` | `~/Desktop` | Folder where your screenshots are saved |
| `MAX_FILENAME_LENGTH` | `50` | Maximum characters in the generated filename |
| `INCLUDE_DATE` | `true` | Add today's date to filenames |

## API Costs

- **Google Gemini**: Free tier includes 15 requests/minute, 1,500 requests/day
- **Anthropic Claude**: ~$0.01-0.02 per screenshot (paid)

For most users, the free Gemini tier is more than enough.

## Run Automatically on Startup

To have the watcher run continuously in the background (even after restarting your Mac):

### Step 1: Create a Launch Agent

```bash
mkdir -p ~/Library/LaunchAgents
cat > ~/Library/LaunchAgents/com.screenshot-renamer.plist << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.screenshot-renamer</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/python3</string>
        <string>menubar.py</string>
    </array>
    <key>WorkingDirectory</key>
    <string>~/Desktop/screenshot-renamer</string>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
</dict>
</plist>
EOF
```

> **Note:** Update the `WorkingDirectory` path if you installed the project somewhere else.

### Step 2: Load the Launch Agent

```bash
launchctl load ~/Library/LaunchAgents/com.screenshot-renamer.plist
```

The menu bar app will now start automatically when you log in.

### To Stop Auto-Start

```bash
launchctl unload ~/Library/LaunchAgents/com.screenshot-renamer.plist
rm ~/Library/LaunchAgents/com.screenshot-renamer.plist
```

## Processing Large Historical Batches

If you have hundreds or thousands of old screenshots to rename:

### Estimate the Cost First

```bash
# Count how many unprocessed screenshots you have
ls ~/Desktop/Screenshots/Screenshot* 2>/dev/null | wc -l
```

- **Gemini (free)**: ~1,500 screenshots/day (free tier limit)
- **Claude (paid)**: ~$0.01-0.02 per screenshot

### Run a Large Batch

```bash
source venv/bin/activate

# Process all unprocessed screenshots (most recent first)
python main.py --batch

# Or process in chunks (e.g., 500 at a time)
python main.py --batch --limit 500
```

The tool processes most recent screenshots first, so your newest files get renamed even if you hit rate limits.

### Tips for Large Batches

- **Gemini free tier**: Run 500-1000 at a time, wait an hour if rate limited
- **Claude**: No real limits, but costs add up (~$10-20 for 1000 screenshots)
- Run overnight for very large batches

## Troubleshooting

**"No module named 'rumps'"**
Make sure you activated the virtual environment: `source venv/bin/activate`

**"GEMINI_API_KEY not found"**
Make sure you created the `.env` file and added your API key.

**Screenshots aren't being detected**
- Check that `WATCH_FOLDER` in `.env` matches where your screenshots are saved
- Make sure "Start Watching" is enabled in the menu bar app

**"Rate limited" error**
The free Gemini tier has limits. Wait a minute and try again, or switch to Claude.

## License

MIT

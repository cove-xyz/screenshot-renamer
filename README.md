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

## Setup Instructions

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

Also update `WATCH_FOLDER` to where your screenshots are saved:

```
WATCH_FOLDER=~/Desktop/Screenshots
```

> **Tip:** On macOS, screenshots go to Desktop by default. If you've changed this in System Settings > Screenshots, use that folder path.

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

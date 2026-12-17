# FNTD Macro - overnight multi-account farmer (build 7)

The FNTD Macro app (`FNTD Macro.exe`, build 7) for the Roblox game Five Nights TD Legacy, plus the
PowerShell farmer that runs Night 1-2 on up to four accounts at the same time.

## What the farmer does

- Opens up to four Roblox accounts side by side, each from its own browser profile.
- Walks each account from the lobby into the elevator and starts World 1, Night 2.
- Places three copies of the unit in the hotbar, upgrades them, and holds the base to wave 15.
- Counts every win and loss from the result screen, presses YES and picks 1-2 again (no lobby walk needed).
- Reopens a client that crashes, presses Reconnect after an internet drop, and walks the account back in.
- A watchdog restarts the farmer if it stops.

### Result of the first full night

201 wins across 4 accounts in about 6.75 hours, about 30 wins an hour (50, 50, 51 and 50 per account,
16 counted losses). A clean stretch runs nearer 38 an hour; walks, reopened clients and one internet drop
account for the difference.

## What you need

- Windows 10 or 11, a 3440x1369 Roblox client area (the click positions in `tools\scout` are measured at that size).
- Google Chrome installed in `C:\Program Files\Google\Chrome\Application`.
- Windows PowerShell 5.1 (the built-in `powershell.exe`). Do not run the farmer with PowerShell 7 (`pwsh`): the text reader needs 5.1.
- About 2 GB of free memory per account. Set Roblox graphics to the lowest level.
- Each account needs one unit in its hotbar that can hold Night 1-2 when placed three times and upgraded.
- An access code for the app. `FNTD Macro.exe` asks for one the first time it starts.

## Set-up

1. Download this `farmer` folder and keep its layout (`FNTD Macro.exe`, `font\`, `tools\`, `alts\`).
2. Start `FNTD Macro.exe`, enter your access code, and choose stage **1-2** in the stage list.
3. In the app, get a macro for stage 1-2 (Main tab, SUGGESTED MACROS, 1-2, GET). The farmer only uses the app for
   the lobby walk, but the app must have a 1-2 plan or it never reports that the match started. Close the app again.
4. Set up your accounts (see below).
5. Copy `alts_registry.example.txt` to `alts_registry.txt` and fill it in.

### Setting up your own accounts

Each account lives in its own Chrome profile folder so that several can be signed in at once.

1. Pick a folder per account: `alts\alt1`, `alts\alt2`, and so on. They are empty when you download this.
2. Open Chrome on that folder and sign in to Roblox once:

   ```
   "C:\Program Files\Google\Chrome\Application\chrome.exe" --user-data-dir="<path to this folder>\alts\alt1" https://www.roblox.com/login
   ```

   The app's ALTS tab does the same thing with its ADD ALT button.
3. Still in that browser, open the game page and press Play once. Tick "Always allow" on the "Open Roblox?"
   prompt, and accept or close anything Roblox asks (Terms of Use, the two-step verification reminder).
   The farmer cannot accept Terms of Use for you.
4. Close the browser. Repeat for each account.
5. In `alts_registry.txt`, write one line per account: `Name|folder|slot`.

   ```
   Account1|alts\alt1|1
   Account2|alts\alt2|2
   ```

   `Name` is only a label for the logs. `slot` is the hotbar slot (1 to 5) that holds the unit to place.

Everything inside `alts\altN` (cookies, logins, history) stays on your PC. `.gitignore` blocks it from ever being committed.

## Running it

Leave the PC alone while it runs: the farmer owns the mouse, the keyboard and the front window.

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools\scout\overnight.ps1 -Target 50
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools\scout\watchdog.ps1
```

Start the first line, then the second in another window. `-Target` is only used for the "all accounts reached N wins" message.

What to look at while it runs (all in the `scout` folder, created on first run):

| File | What it holds |
|---|---|
| `overnight_status.txt` | one line per account: wins, losses, current wave |
| `overnight_events.txt` | wins, losses, walks, reopened clients, errors |
| `overnight_log.txt` | everything, including each placement and upgrade |
| `overnight_wins.txt` | the counts, kept across restarts |
| `debug\` | screenshots of losses, lobby drops and screens it did not recognise |

Read `overnight_events.txt` if you want to follow along live. Do not keep `overnight_log.txt` open in a tool that locks it.

## Stopping it

Create an empty file named `tools\scout\stop_overnight.txt`. The farmer and the watchdog both stop within a few
seconds. **Delete that file before you start again.**

To leave one account alone without stopping the rest, create `tools\scout\skip_<Name>.txt` (the name from
`alts_registry.txt`). Delete it to bring the account back.

## Known limits

- Click positions are for a 3440x1369 client. Other sizes need re-measuring.
- The result screen only stays for about 10 seconds. If the farmer is busy with another account's lobby walk at
  that moment, the result is missed and that account has to walk in again.
- A lobby walk takes the whole PC for about a minute, so with several accounts running a walk may wait a while.
- Some matches start with the camera turned and the usual spots are refused. The farmer tries nearby spots, but
  those matches are sometimes lost.
- The published scripts differ from the ones used for the result above in three ways: paths are relative, the
  account list comes from `alts_registry.txt`, and the lobby walk is started from `FNTD Macro.exe` instead of
  the script it was built from. Those changes were syntax-checked but not run overnight.
- `Live view ON.cmd` and `Live view OFF.cmd` are included as they are, but the uploader script they start
  (`tools\live`) is not published, so they do nothing here.

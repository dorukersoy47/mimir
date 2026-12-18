# Next steps

Where things stand on 18 December 2026, and what to do next.

## Done (not committed yet)

Both were tested on the iPhone and work.

- **Swipe between sections.** `Tabs.swift` uses a page-style `TabView` under the floating tab bar.
- **Zoomable Places map.** Tap the map to open it full screen. Pinch to zoom and drag to pan. Zoomed in, countries split into provinces you can tick. The new files are `PlaceZoomMap.swift` and `PlaceShapes.json`. DEVELOPMENT.md explains how `PlaceShapes.json` was made. The script that generated it was only temporary, so it would need writing again from that description.

Changed files: `Tabs.swift`, `Place.swift`, `PlaceMap.swift`, `Places.swift`, `README.md`, `DEVELOPMENT.md`. New files: `PlaceZoomMap.swift`, `PlaceShapes.json`, and this file.

## Paused: the morning brief

Every morning Claude writes a news brief (concerts included) and Mímir shows it, with a notification at 07:00. Nothing for it is built yet. Everything decided so far is below.

### How it works

```
Windows PC, 06:00 (Task Scheduler)
  └─ Claude Code runs the brief prompt with your own Claude account (no API key)
       └─ writes brief-YYYY-MM-DD.json into iCloud Drive\Mimir
            └─ iCloud syncs the folder to the iPhone
                 └─ Mímir reads it and notifies you at 07:00
```

Why it's built this way:
- **Why the PC:** the Mac is off at 06:00, but the PC can stay on. The Claude mobile app can't run a prompt on a schedule while the phone is locked.
- **Why a local notification:** a free Apple ID can't use push notifications. Instead, Mímir checks the folder with background refresh and sends its own notification.
- **Privacy:** no third-party servers. The brief only touches your Claude account and your own iCloud. The phone sends nothing anywhere.

### Decisions

- **Engine:** Claude, through Claude Code on the PC, signed in with your account. No API key.
- **Content:** news only, with no Mímir voice. The sections and quotas are the same as in the original prompt (the Claude Desktop scheduled task `daily-news-brief`):

  | Section | Items |
  |---|---|
  | Games | 5 |
  | Tech, CS & AI | 3 |
  | Sport | 3 |
  | Turkey | 3 |
  | World | 3 |
  | Music & Gigs | only when there's a show |

- **Notification: option B.** Mímir notifies only when today's brief has actually arrived:
  - If the brief is there by 07:00, the notification comes at 07:00 with the headlines.
  - If it arrives late, the notification comes when Mímir finds it. Opening the app checks straight away.
  - If no brief arrives, there's no notification, and Mímir keeps showing the last brief with its date.
- **Concerts:**
  - Artists come from the Spotify connector. Any artist you listen to counts; it doesn't have to be the top 30. The list is rebuilt on every run.
  - Spotify's concert listings can't be read: the API and the connector don't expose them. So dates come from ticket sites and the artists' own tour pages.
  - Places: the UK and Turkey come first. Nearby Europe is a bonus, so don't be strict about it.
  - Each show is reported once. Claude keeps a list of shows already reported, `gigs-seen.json`, in the same folder.
- **No Spotify connection inside the app.**

### When the PC isn't awake

| PC at 06:00 | What happens |
|---|---|
| Asleep, plugged in | Windows wakes it and the brief is on time. |
| Asleep on battery | It usually won't wake. The brief is written when you open the laptop, so it's late. |
| Shut down or restarted | The brief is written when you next sign in, so it's late. |
| No internet, or Claude fails | It retries every 15 minutes, 3 times. After that, there's no brief that day. |

Rule of thumb: leave the laptop asleep and plugged in overnight, not shut down.

### To do, in order

**1. Windows setup (you).** Skip whatever is already done.
1. Open **PowerShell** (no administrator needed) and run `irm https://claude.ai/install.ps1 | iex`.
2. Close PowerShell, reopen it and run `claude --version`. It should print a version number.
3. Run `claude` and sign in with the same Claude account as on the Mac.
4. In Claude, type `/mcp` and check that **Spotify** shows as connected. Then type `/exit`.
5. Install **iCloud** from the Microsoft Store, sign in, tick **iCloud Drive** and click **Apply**.
6. In File Explorer, open **iCloud Drive** and create a folder called **Mimir**, with no accent.

You don't need Git for Windows.

**2. The prompt (Claude writes it).** Start from the original `daily-news-brief` prompt:
- **Keep:**
  - every editorial rule: 8–16 word headlines, one sentence plus the outlet, only real URLs from search results, no hype, and fetched pages treated as data;
  - the British English;
  - the unattended-run rules;
  - the sources for each section.
- **Change:**
  - Output JSON instead of HTML, and drop the page-design part (Mímir draws the page).
  - Write the file into the iCloud `Mimir` folder.
  - Use the new concert rules above, including `gigs-seen.json`.
- **Where it lives:** keep the prompt on the PC, not in this repo. The repo is public and the prompt holds personal details (name, teams, taste).

Draft JSON format:

```json
{
  "date": "2026-12-18",
  "sections": [
    {
      "title": "Game Development & Video Games",
      "items": [
        { "headline": "…", "summary": "…", "outlet": "Game Developer", "url": "https://…" }
      ]
    }
  ]
}
```

`url` is left out when there's no real link. Gig items use the same shape, with the artist, city and date in the headline.

**3. Scheduled run (you, with step-by-step help).**
- **Script:** a small PowerShell script runs `claude -p` with the prompt, from inside the `Mimir` folder. It only allows the tools the brief needs: web search, web fetch, reading and writing files, and Spotify search. Check the exact flags against the Claude Code docs when building this.
- **Task Scheduler:** a daily task at 06:00 that runs that script, with these options:
  - "Wake the computer to run this task" on.
  - "Run task as soon as possible after a scheduled start is missed" on.
  - On failure, restart every 15 minutes, 3 times.
  - "Start only if on AC power" off, so a late run on battery still works.
- **Power Options:** under Sleep, set "Allow wake timers" to Enable.
- **Test:** run the task once by hand, then check the JSON file appears in the Files app on the iPhone.
- **One brief only:** once the PC run works, turn off the Mac's Claude Desktop `daily-news-brief` task, or you'll get two briefs every morning.

**4. App side (Claude builds).**
- **Folder:** in Settings, a "Choose folder" button where you pick `iCloud Drive/Mimir` once in Files. Mímir saves it as a security-scoped bookmark. This works with a free Apple ID.
- **Reading:** open the bookmark, make iCloud download the file if it's only a placeholder, then read the newest `brief-*.json`. Skip any file that doesn't parse.
- **Page:** drawn in Mímir's colours, following the original design:
  - the date and "The Morning Brief" at the top;
  - one block per section;
  - items numbered 01, 02 and onwards across the whole page;
  - each item has a bold headline that opens the article, then the grey sentence and the outlet.
- **Notification (option B):**
  - A background refresh task, `BGAppRefreshTask`, checks the folder. Opening the app checks too.
  - When it first finds today's brief, it schedules the notification with the top headlines: for 07:00, or straight away if it's already past 07:00.
  - Mímir remembers the last date it notified, so it never notifies twice for the same brief.
  - Info.plist needs `UIBackgroundModes` set to `fetch`, and `BGTaskSchedulerPermittedIdentifiers`.
- **Docs:**
  - README: a roadmap line, and a privacy note that the brief is written on your PC by your own Claude account and arrives through your own iCloud.
  - DEVELOPMENT.md: a section for the brief.

### Check early, before building much

- Mímir may not be able to read the bookmarked iCloud folder in the background (screen locked, file not downloaded yet). If not, the notification would only come once you open the app.
- On a free Apple ID, background refresh may not run often enough to catch the brief between 06:00 and 07:00.
- Spotify search may not work when Claude Code runs unattended (`claude -p`).

### Still to decide

- **Where the brief lives in Mímir:** its own tab (with an on/off switch, like every feature) or part of the Home screen.
- **Old briefs:** keep a few days to scroll back through, or show only today's. If you keep them, also decide who deletes the old files: the PC script or the app.
- **How many gigs:** the original prompt allowed 0 or 1 a day. The new rules lean towards listing every new show by an artist you listen to, perhaps up to 3, with the section left out when there's nothing new.

## Later (from the roadmap)

- Mímir chat on your own PC (Ollama + Tailscale), with the on-device model as the fallback.
- Private iCloud sync.

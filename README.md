<p align="center">
  <img src="docs/ui/hero.svg" alt="IthiriBar: your AI coding limits, live in the menu bar" width="100%">
</p>

<p align="center">
  <b>Codex · Claude Code · Gemini app · Antigravity</b><br>
  A macOS menu bar app that shows how much of your limits you have used, and what your coding sessions are doing now.
</p>

<p align="center">
  <a href="#install">Install</a> &nbsp;·&nbsp;
  <a href="#where-the-figures-come-from">Sources</a> &nbsp;·&nbsp;
  <a href="#privacy">Privacy</a> &nbsp;·&nbsp;
  <a href="#known-limits">Known limits</a>
</p>

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/ui/dark.png">
  <img src="docs/ui/light.png" alt="The panel in its three styles: Orbit, Tiles and Timeline" width="100%">
</picture>

<p align="center"><sub>Three styles: Orbit, Tiles and Timeline, each in light and dark. In light mode, Tiles and Timeline look like an LCD screen. The picture shows sample data.</sub></p>

## What it shows

<table>
  <tr>
    <td width="50%" valign="top"><b>Limits</b><br>Every window with its percentage and the time until it resets.</td>
    <td width="50%" valign="top"><b>Live sessions</b><br>Running Codex, Claude Code and Antigravity sessions, with tokens, model and effort. They update every two seconds while the panel is open.</td>
  </tr>
  <tr>
    <td valign="top"><b>Menu bar</b><br>Each provider in turn, three seconds each, with its fullest window.</td>
    <td valign="top"><b>Alerts</b><br>A message when a window reaches a mark you choose, and when a provider's service goes down or comes back.</td>
  </tr>
</table>

**Only real figures.** A figure that is old, or that could not be read again, is marked "stale", and no estimate is ever shown as a limit. "Forecast: full in about 2h" under a limit is a calculation from your pace so far, always called a forecast, and can be turned off.

## At the notch

Click the notch to open the panel with everything on one page; pointer opening is optional in Settings. The menu bar item stays, also on Macs without a notch. If you hide it in Settings, IthiriBar draws a notch on every display that has none, so there is always a way in. In full screen the app draws nothing black (macOS itself keeps the strip beside a real notch black; a switch in Settings gives it the colour of the app below while the sign is there, and needs the Screen Recording permission): the sign's figures stand there alone, and only while an agent works or waits for you. On a display without a notch a click at the very top edge, in the middle, opens the panel. The eye at the top of the panel turns the notch off: then nothing is seen there but messages, and a click in its place still opens the panel.

- **Messages** for a few seconds when Claude Code or Codex has finished, or when Claude Code waits for your answer.
- **Live sign** (off at first): the 5-hour and weekly limits beside the closed notch, taking turns with your running sessions. The line is what you have used, the white dot how much of the time is over: a line that is past its dot means you are using it fast. It can cover long menus.
- **Calendar** (off at first): your next meeting, 30 days of events, a Join button and minute-by-minute reminders from 5 minutes before a meeting, from the accounts you have added to macOS, Google's included.
- **Tools:** Tailscale (connect, exit node, addresses), keep awake (also with the lid closed, with the screen on, for some hours, or from the start), and the brightness of an external monitor.
- **Kavulu** (Sinhala for "windows", off at first): hold a key and point in a direction, or press a second key, to put the window in front into a half, a corner, full size, full screen or on the next display. Also as buttons in the panel. Needs macOS's Accessibility permission; keys, buttons and gap are in Settings > Kavulu.
- **Smart home:** enter the address of your smart home's page, and the panel shows whether it is connected; a click opens it.
- **Keyboard shortcut** of your choice, and a **history** of your limits for 7 or 30 days.

Each part has its own switch in Settings.
You can hide this Mac's addresses beside the notch before sharing your screen.

## Install

You need:

- macOS 26 or later. Tested on macOS 27.3 with Apple silicon only.
- The command line tools of the providers you use, signed in: `codex`, `claude` and `agy`. The Gemini app needs no tool.

Xcode is not needed. Install Apple's Command Line Tools with the macOS 26.5 SDK, then:

```sh
scripts/build-app.sh
cp -R build/IthiriBar.app /Applications/
open /Applications/IthiriBar.app
```

Run the app from Applications. A copy inside Documents makes macOS ask for access to your documents, which the app does not need.

If your SDK is somewhere else, set `SDKROOT` first. The macOS 27 SDK does not work without Xcode.

<details>
<summary>Run the tests</summary>

```sh
scripts/test.sh
```

</details>

## Where the figures come from

| Provider | Source |
|---|---|
| Codex | `codex app-server`, and the session files in `~/.codex` |
| Claude Code | `claude -p "/usage"`, and the session files in `~/.claude` |
| Antigravity | `agy usage --json`, and the conversation files in `~/.gemini` |
| Gemini app | The text of your own page at `gemini.google.com/usage` |
| Service status | The providers' public status pages |

Limits are read every 10 minutes, and at most every 2 minutes when you open the panel or press refresh.
If a provider read fails, Try again retries just that provider unless it asked you to wait.

## Privacy

- IthiriBar has no server and no analytics.
- It does not read the providers' tokens, your Keychain or your browser's cookies. The providers' own tools do the signing in.
- For the Gemini app you sign in to Google in a window that IthiriBar opens. Its browser data is separate from your other browsers. IthiriBar reads only the usage page's text, never your password.
- That sign-in stays on your Mac until you choose **Settings > Agents > Disconnect**, which deletes it.
- Session files are read, never changed. Their text is not logged or stored.
- The calendar is read only after you turn it on and macOS has asked you. Events are not stored or sent.
- The history holds only the limit, the day and the percentage. It stays on your Mac, and "Clear history" deletes it.
- The optional colour beside the notch needs Screen Recording permission. While the sign is shown in full screen, it reads one line of the screen just below the strip; nothing is kept or sent.
- Settings, including your home server's address, and the last limits read are saved only on this Mac.
- Notifications never contain session text or a meeting title. Clicking one of this Mac's or Tailscale's addresses copies it to the clipboard.
- IthiriBar asks the public status pages of Claude and OpenAI (you can turn this off), `api.anthropic.com` to see whether the internet answers, Google's Gemini page after you sign in, and your own home server after you enter its address. It only reads the home server's state; nothing is changed there. The providers' own tools speak to their providers.

## Known limits

- The providers can change their tools and pages at any time. IthiriBar then shows "unavailable" until it is updated.
- The Gemini app's page is read in English.
- macOS hides the menu bar while an app is in full screen, and IthiriBar with it.
- The app is not notarized by Apple, so build it yourself.

## Logos

The providers' logos are their trademarks and are not in this project. System symbols are shown instead.

IthiriBar is not made, approved or supported by OpenAI, Anthropic or Google.

## License

MIT, see [LICENSE](LICENSE). Parts of the code come from another MIT project: see [LICENSE-third-party](LICENSE-third-party).

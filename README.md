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

On a Mac with a notch, rest the pointer on it or click it: a panel opens with everything on one page. The menu bar item stays, also on Macs without a notch. If you hide it in Settings, IthiriBar draws a notch on every display that has none, so there is always a way in.

- **Messages** for a few seconds when Claude Code or Codex has finished, or when Claude Code waits for your answer.
- **Live sign** (off at first): the 5-hour and weekly limits beside the closed notch, taking turns with your running sessions. It can cover long menus.
- **Calendar** (off at first): your next meeting, 30 days of events and a Join button, from the accounts you have added to macOS, Google's included.
- **Google Chat** (after you sign in, from the panel): several accounts, new messages at the notch, reading and answering on Google's own page.
- **Tools:** Tailscale (connect, exit node, addresses), keep awake (also with the lid closed, with the screen on, for some hours, or from the start), and the brightness of an external monitor.
- **Windows** (off at first): hold a key and point in a direction, or press a second key, to put the window in front into a half, a corner, full size, full screen or on the next display. Also as buttons in the panel. Needs macOS's Accessibility permission; keys, buttons and gap are in Settings > Windows.
- **Smart home:** enter the address of your smart home's page, and the panel shows whether it is connected; a click opens it.
- **Keyboard shortcut** of your choice, and a **history** of your limits for 7 or 30 days.

Each part has its own switch in Settings.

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

## Privacy

- IthiriBar has no server and no analytics.
- It does not read the providers' tokens, your Keychain or your browser's cookies. The providers' own tools do the signing in.
- For the Gemini app you sign in to Google in a window that IthiriBar opens. Its browser data is separate from your other browsers. IthiriBar reads only the usage page's text, never your password.
- That sign-in stays on your Mac until you choose **Settings > Agents > Disconnect**, which deletes it.
- Session files are read, never changed. Their text is not logged or stored.
- The calendar is read only after you turn it on and macOS has asked you. Events are not stored or sent.
- Google Chat runs on Google's own page, in a separate browser for each account. New messages are kept in memory only, and removing an account deletes its browser data.
- The history holds only the limit, the day and the percentage. It stays on your Mac, and "Clear history" deletes it.
- Your home server is asked only after you enter its address, and only for its state; nothing is changed there.

## Known limits

- The providers can change their tools and pages at any time. IthiriBar then shows "unavailable" until it is updated.
- The Gemini app's page is read in English.
- On a network without internet access, `claude` can repeat its last figure, and IthiriBar shows it as new.
- macOS hides the menu bar while an app is in full screen, and IthiriBar with it.
- Google Chat costs the memory of one browser page for each account. Chats that were unread before the app started are shown as a number only.
- The app is not notarized by Apple, so build it yourself.

## Logos

The providers' logos are their trademarks and are not in this project. System symbols are shown instead.

IthiriBar is not made, approved or supported by OpenAI, Anthropic or Google.

## License

MIT, see [LICENSE](LICENSE). Parts of the code come from another MIT project: see [LICENSE-third-party](LICENSE-third-party).

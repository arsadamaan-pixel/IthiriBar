<p align="center">
  <img src="docs/ui/hero.png" alt="IthiriBar open under the notch: limits of four AI tools, live sessions, the next meeting and tools" width="100%">
</p>

<p align="center">
  <b>Codex · Claude Code · Gemini app · Antigravity</b><br>
  A free, open source Mac app. See how much of your limits you have used, and what your coding agents are doing now.
</p>

<p align="center">
  <a href="https://ithiribar.pages.dev"><b>Website, film and download</b></a>
</p>

<p align="center">
  <a href="#limits">Limits</a> &nbsp;·&nbsp;
  <a href="#live-sessions">Live sessions</a> &nbsp;·&nbsp;
  <a href="#at-the-notch">Notch</a> &nbsp;·&nbsp;
  <a href="#next-meeting">Next meeting</a> &nbsp;·&nbsp;
  <a href="#kavulu-move-and-size-windows">Kavulu</a> &nbsp;·&nbsp;
  <a href="#keep-awake">Keep awake</a> &nbsp;·&nbsp;
  <a href="#monitor-brightness">Monitor</a><br>
  <a href="#tailscale">Tailscale</a> &nbsp;·&nbsp;
  <a href="#smart-home">Smart home</a> &nbsp;·&nbsp;
  <a href="#alerts-and-service-status">Alerts</a> &nbsp;·&nbsp;
  <a href="#history">History</a> &nbsp;·&nbsp;
  <a href="#install"><b>Install</b></a> &nbsp;·&nbsp;
  <a href="#privacy">Privacy</a>
</p>

<br>

## Limits

<p align="center"><img src="docs/ui/limits.png" alt="The limits of Codex and Claude as rings, with the time until each resets" width="100%"></p>

Every limit of every provider, with the percentage you have used and the time until it starts again. Click a time to see the clock time instead.

- **Forecast:** "full in about 7h" is worked out from your pace so far. It is always called a forecast, and can be turned off.
- **Only real figures:** a figure that is old, or that could not be read again, is marked "stale". No estimate is ever shown as a limit.

## Live sessions

<p align="center"><img src="docs/ui/sessions.png" alt="Three sessions with model, effort, context and tokens, two of them working" width="100%"></p>

Every running Codex, Claude Code and Antigravity session, with its model, effort, context and tokens, and whether it is working or idle, or, for Claude Code, waiting for you. They update every two seconds while the panel is open.

## At the notch

Click the notch, and the panel opens with everything on one page. It stays until you click elsewhere or press Escape. You can also choose a keyboard shortcut, or let it open when the pointer rests on the notch.

### Live sign

<p align="center"><img src="docs/ui/sign.png" alt="The sign beside the closed notch: limits at rest, a running session, and Claude Code waiting" width="100%"></p>

Your 5-hour and weekly limits stand beside the closed notch, and take turns with your running sessions. The line is what you have used, the white dot how much of the time is over. A line past its dot means you are using it fast. Off at first. It can cover long menus, but clicks go through it.

### Messages

<p align="center"><img src="docs/ui/message.png" alt="Messages under the notch: Claude is done, and a meeting is about to start" width="100%"></p>

For a few seconds, when Claude Code or Codex has finished work of ten seconds or more, when Claude Code waits for your answer, and before a meeting. Click a message from an agent to bring that session's app to the front.

### Full screen, and displays without a notch

- **In full screen** the sign's figures stand there alone, with nothing black behind them, and only while an agent works or waits for you.
- **Beside a real notch** macOS itself keeps a black strip in full screen. A switch in Settings gives it the colour of the app below while the sign is there. It needs the Screen Recording permission.
- **Without a notch** the menu bar item opens the panel. If you hide it in Settings, IthiriBar draws a notch on every display that has none. In full screen, click the very top edge, in the middle.
- **The eye** at the top of the panel turns the notch off. Then only messages are seen there, and a click in its place still opens the panel.

## Next meeting

<p align="center"><img src="docs/ui/meeting.png" alt="The next meeting with a Join button, and the events after it" width="100%"></p>

Your next meeting with a **Join** button, and your events of the next 30 days. From 5 minutes before a meeting a message counts the minutes. It uses the accounts you have added to macOS, Google's and Apple's, and you choose which calendars are shown. Off at first.

## Kavulu: move and size windows

<p align="center"><img src="docs/ui/kavulu.png" alt="A wheel at the pointer and an outline on the left half of the screen, where the window will go" width="100%"></p>

*Kavulu* is Sinhala for "windows". It puts the window in front where you want it, in one of three ways:

1. **Point.** Hold the key (Left Option at first) and move the pointer in a direction. A wheel shows the choice and an outline shows the place. Let go, and the window moves there. Escape or a click ends it without moving anything.
2. **Press a second key.** Hold the key and press one of these:

   | Key | What happens |
   |---|---|
   | <kbd>←</kbd> <kbd>→</kbd> | The window takes the left or right half |
   | <kbd>↑</kbd> | The window goes into full screen |
   | <kbd>↓</kbd> | All the other windows are minimized |
   | <kbd>Return</kbd> | The window fills the screen, with the menu bar still there |
   | Keypad <kbd>7</kbd> <kbd>9</kbd> <kbd>1</kbd> <kbd>3</kbd> | The window takes that corner |

3. **Click a button** in the panel.

Top and bottom half, centre, next display and back to where it was can get a key too. You can change every key, the buttons, and the gap between windows in Settings > Kavulu. Off at first. It needs the Accessibility permission. While the held key is down, the keys in the list do not reach the app in front.

## Keep awake

<p align="center"><img src="docs/ui/awake.png" alt="The Keep awake tile, turned on with the lid closed too" width="100%"></p>

One switch keeps your Mac from going to sleep by itself, so a long agent run is not cut off.

- **Lid closed:** it can go on with the lid closed too. Do not put the Mac in a bag then: it can get hot.
- **Screen:** choose whether the screen stays on as well.
- **Time:** let it turn itself off after 1, 2, 4, 8 or 12 hours, or never.
- **At the start:** it can turn on by itself when IthiriBar starts.
- **Safety:** it turns itself off when the battery runs down to 10%, when the Mac is too hot, and when IthiriBar quits.

## Monitor brightness

<p align="center"><img src="docs/ui/monitor.png" alt="The Monitor tile with a brightness slider at 70%" width="100%"></p>

A slider for the brightness of each external monitor, without reaching for the buttons on the monitor. IthiriBar sets the monitor's own brightness over the cable. A monitor that does not answer is darkened in software instead, and the tile says so.

## Tailscale

<p align="center"><img src="docs/ui/tailscale.png" alt="The Tailscale tile: on, two devices online" width="100%"></p>

Connect and disconnect, see which of your devices are online, copy an address with a click, and choose an exit node. It asks before it changes the exit node. You need the Tailscale app.

## Smart home

<p align="center"><img src="docs/ui/home.png" alt="The Smart home tile, connected" width="100%"></p>

Enter the address of your own smart home's page. The tile shows whether it is connected, and a click opens the page. You can add a second address for when you are away. For a server that tells whether the home works, IthiriBar can also say when it stops working and when it works again.

## Alerts and service status

- **Usage alerts:** a notification when a limit reaches a mark you choose, from 50% to 100% (80% and 90% at first). Once for each mark, not on every read.
- **Service status:** IthiriBar reads the public status pages of the providers, and says when a service stops working and when it works again.

## History

The highest percentage of each limit on each day, as a chart of 7 or 30 days in Settings. It stays on your Mac, and "Clear history" deletes it.

## Three styles, light and dark

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/ui/dark.png">
  <img src="docs/ui/light.png" alt="The menu bar panel in its three styles: Orbit, Tiles and Timeline" width="100%">
</picture>

<p align="center"><sub>The menu bar panel in Orbit, Tiles and Timeline, each in light and dark. In light mode, Tiles and Timeline look like an LCD screen. The menu bar item shows each provider in turn. All pictures show sample data.</sub></p>

**More in Settings:** this Mac's addresses beside the notch (hide them before you share your screen), the order of the panel's sections, the background's opacity, the Dock icon, and launch at login. Tailscale, Kavulu, Keep awake and Monitor each have a switch, and are off until you turn them on.

## Install

You need:

- macOS 26 or later. Tested on macOS 27.3 with Apple silicon only.
- The command line tools of the providers you use, signed in: `codex`, `claude` and `agy`. The Gemini app needs no tool.

1. Download `IthiriBar.dmg` from the [latest release](https://github.com/arsadamaan-pixel/IthiriBar/releases/latest) and open it.
2. Drag IthiriBar onto the Applications folder beside it, then open it from Applications.
3. Apple has not checked the app, so macOS stops it the first time. Go to **System Settings > Privacy & Security** and click **Open Anyway**.

From then on it keeps itself up to date: it looks for a new version every four hours and installs it while none of its windows is open and "Keep awake" is off. To stop that, turn off **Settings > General > Update IthiriBar by itself**.

### Build it yourself

Xcode is not needed. Install Apple's Command Line Tools with the macOS 26.5 SDK, then:

```sh
scripts/build-app.sh
cp -R build/IthiriBar.app /Applications/
open /Applications/IthiriBar.app
```

Run the app from Applications. A copy inside Documents makes macOS ask for access to your documents, which the app does not need.

A copy you build yourself never updates itself.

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
- A downloaded copy asks GitHub for new versions. Nothing about you or your Mac is added to that, but GitHub sees your IP address, as with any download. An update is installed only if it carries the project's own signature.
- Settings, including your home server's address, and the last limits read are saved only on this Mac.
- Notifications never contain session text or a meeting title. Clicking one of this Mac's or Tailscale's addresses copies it to the clipboard.
- IthiriBar asks the public status pages of Claude and OpenAI (you can turn this off), `api.anthropic.com` to see whether the internet answers, Google's Gemini page after you sign in, and your own home server after you enter its address. It only reads the home server's state; nothing is changed there. The providers' own tools speak to their providers.

## Known limits

- The providers can change their tools and pages at any time. IthiriBar then shows "unavailable" until it is updated.
- The Gemini app's page is read in English.
- macOS hides the menu bar while an app is in full screen, and the menu bar item with it. The notch can still be clicked.
- The app is not notarized by Apple, so macOS asks you to allow it once, after the first download.

## Logos

The providers' logos are their trademarks and are not in this project. System symbols are shown instead.

IthiriBar is not made, approved or supported by OpenAI, Anthropic or Google.

## License

MIT, see [LICENSE](LICENSE). Parts of the code come from another MIT project: see [LICENSE-third-party](LICENSE-third-party).

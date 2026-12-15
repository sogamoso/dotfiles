# macOS → Manual Setup

The installer (`bootstrap`) handled everything that can be automated. This doc covers what's left: the steps that need a human, and, marked **Nothing to do**, the ones bootstrap now automates, kept here to say where their settings live and how to change them. The goal is to finalize the setup to make macOS feel like closer to Omarchy to make the transition between the two systems smoother.

---

## 1. Grant Accessibility Permissions

macOS requires manual approval for any app that controls input or windows.
Open each prompt as it appears during the install, or go here:

**System Settings → Privacy & Security → Accessibility**
- Aerospace
- Granola (types dictation into the focused field, reads it for context)
- Superwhisper (types offline dictation into the focused field)
- Raycast (pastes from clipboard history and the emoji picker)

**System Settings → Privacy & Security → Microphone**
- Granola
- Superwhisper

**System Settings → Privacy & Security → Local Network**
- LocalSend — allow it at the first-launch prompt, or it can't see other devices. The firewall also asks once whether to accept incoming connections; allow that too, or nothing can send to this Mac.

**System Settings → Privacy & Security → Full Disk Access** — whichever terminal you run the installer from. `install/macos/preferences.sh` needs it to turn off transparency (see the opaque menu bar in section 4) and skips that with a warning without it.

**System Settings → Privacy & Security → Automation** — whichever terminal you run the installer from needs **System Events** enabled under it. Without it, every System Events call fails with `-1743 Not authorized to send Apple events`: `install/macos/preferences.sh` skips dark mode and the auto-hidden menu bar, and `install/macos/login-items.sh` adds no login items at all. Both warn and carry on rather than stopping. `dotfiles doctor`, run from a terminal, flags the missing grant; after granting it, rerun those two scripts. The grant goes to whichever process macOS holds responsible for the shell: in a herdr pane that is herdr's server, not the terminal around it, so the entry to turn on is **herdr**. A server still running a binary that `brew upgrade` has since replaced can't be identified at all, and every pane's System Events call is then refused without a prompt, whatever Automation shows; `dotfiles doctor` flags that too, with the restart that fixes it.

---

## 2. Disable Keyboard Shortcuts

Nothing to do. `install/macos/preferences.sh` sets **System Settings → Keyboard →
Keyboard Shortcuts** from `install/lib/symbolic-hotkeys.sh`, and `dotfiles doctor`
flags any that change. These sections are turned off:

1. **Mission Control** — conflicts with AeroSpace workspace bindings. Two stay on, rebound:
   - **Show Notification Center** → `Option + ,`
   - **Turn Do Not Disturb On/Off** → `Option + Ctrl + ,`
2. **Windows** — conflicts with AeroSpace window bindings
3. **Input Sources** — `Option + I` switches language instead (Fn does nothing), and `Ctrl + Space` stays free for the tmux and herdr prefix
4. **Spotlight** — Raycast takes that slot, and `Cmd + Space` goes to Granola's hands-free dictation
5. **Screenshots** — CleanShot takes `Cmd + Shift + 3/4/5` (see step 7)

To change one, edit it in System Settings, then update its line in
`symbolic-hotkeys.sh` to match (`defaults export com.apple.symbolichotkeys -`
shows the values), or the next bootstrap puts it back.

---

## 3. Login Items

Nothing to do. `install/macos/login-items.sh` adds the apps listed in
`install/lib/login-items.sh` and leaves any others alone, and `dotfiles doctor`
names any that stop opening at login. It goes through System Events, so it
needs the Automation grant in section 1.

Raycast and Dropbox show in the list too, from their own settings — Raycast's
Launch at login (section 7) and Dropbox's Preferences → General → **Open Dropbox
upon startup** — not from the script: both remove a login item anything else
adds for them as soon as they start.

---

## 4. Menu Bar

`install/macos/preferences.sh` sets **System Settings → Menu Bar → Menu Bar Controls**: only Wi-Fi, Bluetooth and Text Input show, and Clock always does. Nothing to do here unless one comes back.

Then trim third-party items by hand. macOS keeps this list in an encoded record Control Center owns, so bootstrap leaves it alone. System Settings → Menu Bar → Allow in the Menu Bar — keep only:

- 1Password
- AeroSpace
- CleanShot X
- Codex Computer Use
- Dropbox
- Freedom
- Google Drive
- LocalSend
- ScriptMonitor
- SSMenuAgent
- Tuple

Turn off every other app (Basecamp, Brain.fm, ChatGPT, Claude, Codex, Gemini, Granola, Grok Bot, LanguageTool for Desktop, MacWhisper, Notion, Raycast, Rex, Slack, Superwhisper, Wabi, Zoom, …). Turning one off stops its icon from ever appearing; the app itself keeps working. Raycast needs no icon: SketchyBar's Apple logo opens it.

Brain.fm needs one more step. By default it runs as a menu bar app and positions its window under its icon every time it opens, so with the icon disallowed the window lands in the top-left corner. Brain.fm → Settings → App Behavior → **Run in Separate Window** makes it a normal window, which opens centred and stays where it is put. The AeroSpace rule for it only centres that separate window.

### Opaque menu bar

The menu bar is set to auto-hide, so SketchyBar owns the top strip and the system bar only slides down on hover. SketchyBar sits above it except while it is revealed: macOS 27's MenuBarAgent keeps an unseen window over the strip that swallows the first click on any bar item below it, so `plugins/menu_bar_watch.swift`, started by `sketchybarrc`, raises the bar while the system menu bar is hidden and lowers it the moment it slides out. macOS draws that reveal as translucent glass, which lets SketchyBar show through and puts two overlapping sets of items on screen.

`install/macos/preferences.sh` turns off transparency to prevent this, given Full Disk Access (section 1), but WindowServer only reads the setting at login — it is not enough to write it. If the revealed menu bar looks transparent, log out and back in, or toggle **System Settings → Accessibility → Display → Reduce transparency** off and on.

---

## 5. Authenticate GitHub CLI

`install/dotfiles/git-signing.sh` prompts for `gh auth login` (with the `admin:ssh_signing_key` scope so it can register this machine's Git signing key on GitHub) when run interactively during bootstrap. If you skipped it or need to sign in again, run:

```
gh auth login --git-protocol https --insecure-storage --scopes admin:ssh_signing_key
dotfiles reload
```

`--insecure-storage` keeps the token in `~/.config/gh/hosts.yml` (readable only by you) rather than the login keychain. An SSH session, which is how herdr and `dotfiles update` reach a Mac from another one, can't open the keychain, so gh there reads a keychain token as invalid and the private repos stop updating. `dotfiles doctor` reports it if the CLI is ever signed out, missing the signing-key scope, or keeping its token in the keychain, and gives the command that moves it. The file stays on each machine: nothing stows `~/.config/gh`, and `.gitignore` keeps any `gh/hosts.yml` out of the repo should a copy land there.

---

## 6. Applying a Theme

### Wallpaper

The backgrounds are Omarchy's Tokyo Night set, copied unchanged from [omacom/omarchy-themes-backgrounds](https://github.com/omacom/omarchy-themes-backgrounds), where Omarchy keeps its themes' wallpapers; compare against that repo, not the theme folder in Omarchy itself, when refreshing them. Add the backgrounds folder to the wallpaper list. macOS has no command for this, so it's done in System Settings:

1. System Settings → Wallpaper → **Your Photos** → **Add Photo…** → **Choose Folder…**
2. `Cmd + Shift + G`, paste the path below, then **Open**:

   ```
   ~/Work/sogamoso/dotfiles/themes/tokyo-night/backgrounds/
   ```

3. The folder appears at the bottom of the wallpaper list. Adding it doesn't change the wallpaper, so pick one from it

Remove any older entry for the same folder from a previous checkout path; it points at a folder that no longer exists.

### Screen Saver

The `degr` cask in the Brewfile installs degr, a large clock with the local temperature. Configure its options manually on each Mac: macOS privacy protections block the installer from writing its screen-saver container. `bootstrap` and `dotfiles reload` leave these options to System Settings.

1. System Settings → Wallpaper → Screen Saver → select **degr** (`dotfiles doctor` flags any display left on another one). It's under Other. If it's missing, System Settings was open while it installed: quit System Settings and open it again. Its options sheet can open taller than the screen, hiding Done; `osascript -e 'tell application "System Events" to tell process "System Settings" to click (first button of sheet 1 of sheet 1 of window 1 whose name is "Done")'` clicks it
2. Open degr's **Options** and apply the settings below. Its weather city isn't in the repo, which is public: choose it here, or use the connection's approximate location
3. System Settings → Wallpaper → Clock Appearance → set **Show large clock** to **Never** (prevents the system clock from overlapping with degr's)

| Option | Setting |
| --- | --- |
| Theme | Classic |
| Background colour | Black (`#000000`), fully opaque |
| Font colour | White (`#FFFFFF`), fully opaque |
| Colour by temperature | Off |
| Ambient mode | Off |
| Display mode | Dual monitor |
| Swap clock and temperature between displays | On |
| 24-hour clock | On |
| Feels-like temperature | On |
| IP location fallback | On |

Save with **Done**. `dotfiles doctor` checks that degr is selected on every display; it does not verify these appearance options.

degr replaced Fliqlo. On Sonoma and later the `fliqlo` cask installs Fliqlo 2, a menu bar app that draws its own clock window on its own timer rather than a `.saver`, so System Settings can't choose it, and macOS's screen saver, which locks the Mac, would cover it. degr is one of the few clocks Homebrew still ships as a `.saver`; Clock.saver (`clocksaver`), the other, hasn't had a release since 2023.

### Slack

Slack → Preferences → Appearance → Custom theme → Import theme → paste, then Apply:

```
#1a1b26,#7aa2f7,#9ece6a,#f7768e
```

The four colours Slack's redesign takes (system navigation, selected items, presence, notifications), with the values Omarchy's native Slack theme sets from the palette: background, accent, green and red (`default/themed/slack.json.tpl`). Omarchy applies them live through Slack's own theme store on Linux; here they're pasted once, since Slack keeps the theme in the account. Colour mode Dark, Window gradient and Darker sidebars off, which is the plain dark window Omarchy sets. The ten colour string of the old Themes tab still imports, but Slack keeps only four of its colours.

### Linear

Linear → Settings → Preferences → Interface theme → Custom → paste:

```
#1a1b26,#c0caf5,#13141c,#a9b1d6,#7aa2f7,#1a1b26
```

Omarchy ships no Linear theme, so these are picked from the palette the way its other apps are themed: background, bright foreground for text, dark background for the sidebar with the plain foreground on it, the blue accent, and the background again as the text on accent fills, which reads better on that blue than white. Linear doesn't document the six positions; the order (background, text, sidebar background, sidebar text, accent, text on accent) was read from Linear's own preset strings and the themes on [linear.style](https://linear.style), then confirmed in the app. linear.style's "Tokyo Night" is a community variant off this palette. Linear keeps the theme in the account, so it's pasted once.

---

## 7. Manually-Assigned Hotkeys

Hotkeys assigned inside specific apps (per-machine, not in dotfiles).

### Raycast

Raycast is kept minimal: the launcher, its built-in clipboard history and emoji picker, the script commands in this repo, and as few store extensions as possible. The Pro plan is for the Tokyo Night custom theme, which the free plan doesn't allow, and the MCP server below; Raycast AI and the other Pro features go unused. Its settings live in an encrypted database that nothing can write to directly, so they reach each Mac through an agent instead. `config/raycast/settings.json` lists them by setting id, and once the [Raycast MCP](#raycast-mcp) step is done, ask Claude Code or Codex from the dotfiles checkout:

> Apply config/raycast/settings.json to Raycast through the raycast MCP server: read each setting with get-setting, change only the ones that differ with update-setting, then read them back and report any that didn't take.

Raycast asks to confirm each change. Import the theme first (below), or its entry has nothing to pick. When a setting here changes, change it in both places. The tables below say what each setting is and why; the fallback commands, the script directory and Calendar's meeting options aren't reachable through the server, so those three stay by hand:

| Setting | Where | Value |
|---|---|---|
| Raycast Hotkey | Settings → General | `Option + Space` |
| Launch at login | Settings → General | On. Raycast removes a login item added for it, so this setting is the only way it opens at login |
| Menu bar icon | Settings → General | Off (SketchyBar's Apple logo opens Raycast) |
| Theme | Settings → General → Appearance | Tokyo Night - Omarchy, installed from the link below; not following the system appearance |
| Pop to root | Settings → Launcher → Pop to Root Search | Immediately, so the launcher reopens on an empty search |
| Escape key | Settings → Keyboard → Escape Key Behavior | Close window and pop to root |
| Script directory | Settings → Extensions → Script Commands → Add Directories | `~/.config/raycast/script-commands` |
| Clipboard history | Settings → Extensions → Clipboard History | Keep 7 days |
| Calendar meetings | Settings → Extensions → Calendar → Meetings | Auto Join Meetings and Auto Transcribe Meetings with Granola both on. Raycast handles scheduled meetings and hands them to Granola; Granola's own **Scheduled meetings** notification is turned off below so calls don't prompt twice |
| Fallback commands | Settings → Launcher → Fallback Commands | Google Search, then Search Files; nothing else, Raycast AI included |
| Turned off | Settings → Extensions | Dictation (Granola does it), Raycast for Teams, Raycast Notes, Screenshots (CleanShot does it), Translator, Window Management (AeroSpace owns windows). AI stays on, though Raycast AI isn't used: with it off, the MCP server below offers no tools |

The theme is `themes/tokyo-night/colors.toml` in Raycast's twelve colours. `install/macos/raycast.sh` opens its import link the first time it launches Raycast. To install it again, run this in Rex, then pick it in Settings → General → Appearance:

```sh
open 'raycast-x://theme?version=1&name=Tokyo%20Night%20-%20Omarchy&author=sogamoso&appearance=dark&colors=%231a1b26,%231a1b26,%23c0caf5,%237aa2f7,%237aa2f7,%23f7768e,%23eb927b,%23e0af68,%239ece6a,%237aa2f7,%23ad8ee6,%23bb9af7'
```

The colours go in the order ray.so's import link writes them (`app/(navigation)/themes/lib/url.ts` in `raycast/ray-so`): background and its gradient's second stop, both the terminal background so the window is flat like Rex's; text, the bright foreground; selection and loader, the accent; then red, orange, yellow, green, blue, magenta (Raycast's purple) and bright magenta (Raycast's magenta). Raycast 2 on macOS takes the link on `raycast-x://`, as the ray.so gallery's own Add to Raycast does; it ignores `raycast://theme`. folke's Tokyo Night in the ray.so gallery uses a lighter background (`#292e42`) and a pink magenta, so it doesn't match the terminal.

These match the Vicinae config this replaced: Vicinae closed on Esc and on losing focus, reopened at the root, kept clipboard history for a week, and searched Google and then files when nothing matched. Its AI fallback has no counterpart, since Raycast AI isn't used.

Every other launcher command is an AeroSpace binding to a Raycast deeplink, listed in the README. The first time each one runs, Raycast asks to confirm the deeplink: choose **Always Open Command**.

App aliases, set on each app in Settings → Extensions → Applications, because Raycast ranks by use and the cheatsheets would otherwise outrank the apps they're named after:

| App | Alias |
|---|---|
| Neovim | `nvim`, `vim` |
| Claude | `cx` |
| Codex | `cy` |
| WhatsApp | `wa` |
| Gmail web app | `mail` |
| Google Calendar web app | `cal` |
| Grok web app | `gork` |
| Grok Bot | `bot` |
| Fizzy web app | `f` |

Store extensions are installed by hand from the store. Cloud Sync can carry them and the theme to the other Mac, but it has been unreliable, so check both after signing in. Where an extension asks for a terminal, choose Rex. The list, with the preferences that differ from the defaults:

| Extension | Preferences |
|---|---|
| 1Password | 1Password 8; primary action opens in 1Password, secondary in the browser; close after copying; Auto Renew Authorization off (every 9 minutes it asks the app to authorize, which raises the unlock prompt whenever 1Password has locked) |
| AeroSpace (limonkufu) | Full bindings, menu bar extras and workspace names shown |
| Audio Device (benvp) | System output |
| Brew (nhojb) | Greedy upgrades, pinned first, close after an action |
| Calendar (fuksman) | Alias `qc`; week numbers shown |
| CleanShot X | Only Open Settings and View Uploads kept beside the capture commands; the desktop-icon and recording-preset commands off |
| Color Picker | — |
| Docker | — |
| Downloads Manager | Sorted by date added, deletes to the Trash, hidden files and preview shown |
| F1 Standings | — |
| GIF Search | Medium grid, copies the file, 20 results (typed by hand: the MCP server can't set a text field that holds only digits) |
| GitHub | Default search `author:@me`; clone over HTTPS; open in the browser; include team review requests |
| Gmail Accounts | — |
| Google Calendar | — |
| Google Chrome Profiles (frouo) | Focus an existing window rather than open a new one |
| Google Search (mblode) | The first fallback command |
| Granola | Notion batch size 20 |
| herdr (vlades) | Alias `herdr`; Enter attaches; idle sessions in the menu bar |
| Kill Process | Stands in for Vicinae's Process Manager |
| Linear | Default team `TECH` for Create Issue for Myself |
| Messages | — |
| Notion | Opens pages in Chrome |
| Slack (mommertf) | No AI signature; close the right sidebar |
| Spotify Player | Close after an action; Like, Start DJ, Start Radio and Cycle Repeat on, Dislike off |
| Tailscale | CLI at `/opt/homebrew/bin/tailscale`: these Macs run Homebrew's `tailscaled`, not the Tailscale app |
| Tailwind CSS | — |
| Timers (ThatNerd) | — (it rings until dismissed by default; its menu bar item stays hidden with the menu bar, so SketchyBar shows running timers) |
| Timezone Converter | Sorted alphabetically, world map hidden |
| Vercel | — |
| WhatsApp | Default country set by hand |
| zoxide (mrpunkin) | Fuzzy search; open in Finder, Rex or Neovim |

Left out on purpose: Translate and Google Chrome, which went unused. Vicinae's Agenda and mise extensions have no Raycast counterpart set up.

**Secure Input** deliberately gets no hotkey. It reports which app is holding macOS Secure Input, and Secure Input blocks the event tap AeroSpace reads keys through — a binding would be dead exactly when you need it. Open the launcher (still works: Raycast registers `Option + Space` itself) and run it by name, or run `~/.config/dotfiles/secure-input.sh` in a terminal.

### Raycast MCP

Raycast's MCP server lets Claude Code and Codex use Raycast: its settings, clipboard history, snippets, quicklinks, browser tabs and Focus. It's off on each Mac, and each agent gets a token of its own on each Mac, so neither can come from this public repo:

1. Settings → MCP → Raycast MCP Server: turn the switch on.
2. Connect App → **Claude Code**, then Connect App → **Codex**. Each writes the server and its token into that agent's own config.
3. Under Shared Extensions, share Raycast Settings, Snippets, Quicklinks, Browser, Calculator, Manual, Changelog and Automations, and leave the rest off. The server has no setting for this list, so an agent can't set it. Raycast doesn't ask before a connected agent calls a tool, so the agent's own approval prompts are the only check, and an agent reading a web page or an email could be steered into calling one. Clipboard History, Contacts, Calendar, File Search, Memory, Applications (it can move apps to the Trash), Store, Developer and Send Feedback would hand that agent private data or a way to act on the Mac. Automations is shared anyway, to manage automations from an agent, though an automation it creates runs later without asking. Settings changes are the exception: Raycast asks to confirm each one.

Restart open agent sessions to pick the server up. `dotfiles doctor` warns when the server isn't answering or an agent isn't connected to it. It needs Raycast Pro.

### 1Password

1Password → Settings → General → **Show Quick Access** shortcut → `Option + Shift + /` (Omarchy: SUPER + SHIFT + / → 1Password). It's 1Password's own shortcut rather than an AeroSpace binding, so it still works while Secure Input has AeroSpace's bindings dead — which is when a password field is focused. The full app opens from the menu bar icon (section 11).

### Granola Voice Typing

Dictation, replacing Raycast's: hold Right `⌘` to talk (Omarchy: hold Right Alt, which is Command here), or press `Cmd + Space` for hands-free and again to finish (Omarchy: Alt + Space, which is Command here; Spotlight is off, so the chord is free). Granola is a deliberate departure from Omarchy, whose dictation is Superwhisper: it is already the meeting tool here, Voice Typing is free, and it keeps one history across Macs. The cost is that it needs a connection, which is why Superwhisper stays (below).

Bootstrap sets none of this: Granola keeps these settings in an encrypted preferences file and the dictionary in its local database, and documents no sync for either, so treat every row as per machine. Only the history syncs, through **Store data in the cloud**. On each Mac, grant **Accessibility** and **Microphone** when it asks (section 1), then set Granola → Settings → **Voice typing** to match:

| Setting | Value |
|---|---|
| Enable Voice Typing | On |
| Hold to talk | Right `⌘` (its default is `fn`) |
| Hands-free | Left `⌘` + `Space` |
| Languages | English, Spanish |
| Microphone | System default |
| Screen context | On |
| Auto-add words | On |
| Sound effects | On |
| Mute other audio | On |
| Store data in the cloud | On |
| Local data storage | Delete after 24 hours |
| Styles | Automatic for every kind of app |

Then open **Dictionary** and check the terms below are there; add them if the Mac shows an empty list. **Auto-add words** grows it from spelling fixes, and Screen context catches names visible in the thread being answered, so it starts lean.

Granola's lists only help it recognise a term when spoken. None of them replaces one word with another, so there is no equivalent of Superwhisper's `send as → Sendas` or `slash → /`: add the right spelling and let the model match it, and say the symbol's name, which Granola writes from natural speech. Meeting transcription has its own two lists, separate from the dictation dictionary, so a term wanted in both goes in both. Granola already knows the attendees from the calendar, so their names are not needed in any list.

| List | Where | Terms |
|---|---|---|
| Dictionary (dictation, per Mac) | Settings → Voice typing → Personalization | Sendas, lempira, OKR, OKRs; BCH, INE, SEFIN, CEPAL, BID, IDB, FMI, IMF, Banco Mundial, World Bank; DatoCMS, Buttondown, Attio, Sanity, PostHog, Vercel, Cloudflare, Linear, Notion, Basecamp, Fizzy, Compass, Claude Code, Codex; and the first names of the people written to most, which stay out of this public file. Starred, so Granola weights them most: Sendas, Attio, Sanity and the two names whose spelling can't be guessed from sound |
| Personal jargon (meetings, up to 30) | Settings → Preferences → Language | The Sendas domain, since the workspace isn't Sendas and won't become it, with the institutions in both languages because meetings run in both: BCH, SEFIN, CEPAL, BID, IDB, FMI, IMF, Banco Mundial, World Bank, DatoCMS, Buttondown, Attio, Sanity, plus the institutions and programmes that come up by acronym |
| Workspace jargon (meetings, everyone, up to 50) | Settings → Workspace → General → Language | The tooling, shared with whoever joins the workspace: GitHub, Notion, Linear, Claude, Claude Code, ChatGPT, Codex, herdr, Omarchy, Grok, Grok Bot, Cloudflare, Vercel, PostHog, 1Password, Basecamp, Wabi, Slack, WhatsApp, Ruby, Rails, Ruby on Rails, mise, Tailscale, YouTube, Discord, Neovim, Vim, tmux, ssh, cli, Docker |

In Settings → **Notifications**, turn **Scheduled meetings** off and leave **Auto-detected meetings** on: Raycast's Calendar handles scheduled calls with Auto Join and Auto Transcribe, while Granola still catches unscheduled calls (like Slack huddles or FaceTime) when the mic becomes active.


### Superwhisper

Offline dictation only, on local models, and rare, so it doesn't open at login: open Superwhisper when there is no connection, then press `Option + Ctrl + X` to start and again to stop (the chord Omarchy's dictation had before Alt + Space). It has no hold key; `install/macos/preferences.sh` clears Push to Talk so Granola and Superwhisper never answer the same key. Its toggle ships as `Option + Space`, Raycast's launcher key, and Change Mode as `Option + Shift + K`, the Neovim cheatsheet, so bootstrap moves the toggle to `Option + Ctrl + X` and parks Change Mode on a chord nothing else uses, only because the setting can't be left empty: Local is the default mode, so the switcher isn't meant to be used. If a mode ever needs switching, the menu bar icon and `open superwhisper://mode?key=<mode>` do it.

Sign in to the Pro license once per Mac. Bootstrap turns Filesync on, which then brings the modes, vocabulary and replacements over from the other Macs: a Local mode on Cohere Transcribe and Tiny Aya 3B, the default since Granola covers online, and a Cloud mode on S1-Voice and S1-Language, both with the language on Automatic for English and Spanish. The Local mode's models still download once per Mac, so open that mode once while online. Bootstrap points Superwhisper's folder (recordings, modes, meeting templates) at `~/.local/share/superwhisper`, moving it from wherever it was, so it doesn't sit in the home folder or in iCloud-synced Documents.

Meetings are Granola's, so bootstrap turns Superwhisper's meeting detection and calendar off; otherwise both prompt before every call and both record it. Decline its System Audio permission when asked, since dictation doesn't use it. Recordings stay on the Mac that made them: Filesync carries configuration only, and the recordings folder has to stay local. They live a year, from Keep recordings for.

### CleanShot

No shortcuts to assign. The capture chords are AeroSpace bindings, driven
through CleanShot's URL scheme, so they ship with the repo. CleanShot keeps its
own copies per machine, which would fire alongside them, so
`install/macos/preferences.sh` clears them: **All-In-One** (`Cmd + Shift + 5`),
**Capture Area** (`Cmd + Shift + 4`), **Capture Fullscreen** (`Cmd + Shift + 3`)
and **Capture Text** (`Cmd + Shift + 6`). The chords also take over the macOS
screenshot keys, whose **Screenshots** section step 2 already turns off.
`dotfiles doctor` flags it if an update brings one back.

In CleanShot → Settings:

- **Advanced → Allow URL scheme API** → on. Without it CleanShot drops every `cleanshot://` URL, and all the capture chords do nothing. CleanShot asks once, the first time a URL arrives; a declined prompt leaves the chords dead with no error anywhere. This step is by hand only: CleanShot 5 keeps the toggle somewhere its preferences domain doesn't show (`allowURLSchemesAPI` is absent from `defaults read pl.maketheweb.cleanshotx` with the toggle on), so a value written there was discarded and a doctor check on it reported the toggle off while it was on. If the chords do nothing, turn it off and on again. The tradeoff: with it on, any local app, and any web page whose link you allow to open CleanShot, can start a screen capture or recording. With **Save** and **Upload to Cloud** off, a capture only reaches the clipboard and CleanShot's media folder.
- **General → Export → Export location** → `Downloads`
- **General → After Capture** — for both Screenshot and Recording, enable **Show Quick Access Overlay** and **Copy file to clipboard**. Leave **Save**, **Upload to Cloud & copy link**, **Open Annotate tool**, **Pin to the screen** and **Open Video Editor** off. Set **Copy to clipboard** to **File**.

  With **Save** off nothing is written to the export location automatically. A capture lives in the clipboard and in CleanShot's own media folder, and reaches `Downloads` only when you save it from the Quick Access overlay. That keeps the folder clean at the cost of losing any capture you dismiss without saving.
- **Quick Access → Behavior** → enable **Auto-close**, **Action** → **Close**, **Interval** → **2 minutes**

### Chrome

Picture-in-picture has no built-in key in Chrome, and no AeroSpace binding can
supply one: a video only pops out from a gesture inside the page, so a script
that focuses Chrome and asks for it is refused. Install Google's own
**Picture-in-Picture Extension (by Google)** from the Chrome Web Store, then in
`chrome://extensions/shortcuts` set its shortcut to `Option + P` and the scope
to **Global**, so it works from any app while Chrome is running. One press pops
the video playing in the active tab out, another puts it back. It's the
companion to `Option + Shift + Y`, which opens YouTube as a Chrome tab for this.

The extension stays a per-machine install: the only way to ship it from here is
a managed Chrome policy, which puts a "managed by your organization" banner on
every Chrome window.

### LanguageTool

Nothing to assign. Its Correction and Paraphrasing shortcuts default to
`Ctrl + Option + C` and `Ctrl + Option + P`, both AeroSpace bindings, and with
them set those chords pop LanguageTool up.
`install/macos/preferences.sh` clears both, and `dotfiles doctor` flags it if
an update brings either one back. Its built-in updater can't be turned off (it
switches itself back on at launch); brew autoupdate and it just race to the same
version.

By hand, they're under **Settings… → Shortcuts**, opened from LanguageTool's
menu bar icon. If a chord still does nothing once both are cleared, the cause is
elsewhere: `Ctrl + Option + C` once turned out to be CleanShot's URL scheme API
being off (see CleanShot above).

---

## 8. Set the Default Email Client

Mail and calendar both run as Chrome PWAs (`install/macos/pwas.sh` installs Gmail and
Google Calendar), so there is no native mail client to hand `mailto:` to.

Nothing in the Chrome stack can take the scheme. A Chrome-installed PWA gets a bundle ID of
the form `com.google.Chrome.app.<extension-id>` and declares no `CFBundleURLTypes` at all.
Chrome itself declares only `http`, `https`, `file` and `google-chrome` — no `mailto` — so
`duti -s com.google.Chrome mailto` exits 0 and changes nothing. LaunchServices only lets a
bundle claim a scheme it declares, so neither ever appears in Mail's **Default email
reader** picker.

Chrome's **Settings → Privacy and security → Site settings → Protocol handlers** entry for
`mail.google.com` is still worth allowing, but it is browser-internal routing: it decides
what happens to `mailto:` links clicked *inside Chrome*. It never reaches LaunchServices,
and Chrome never shows up in the scheme dump however it is set.

`install/macos/mailto.sh` closes the gap with an AppleScript applet at
`~/Applications/Gmail Mailto.app`. The applet declares `mailto` in its own `Info.plist`, so
it is eligible to be the system handler, and LaunchServices delivers a clicked link as a
GetURL Apple Event — which only `on open location` receives, so a shell script in a bundle
would get nothing. It percent-encodes the URI, opens
`https://mail.google.com/mail/?extsrc=mailto&url=…` through `open -na 'Google Chrome'
--args --app=`, and exits. `LSUIElement` keeps it out of the Dock.

`--app=` gives a chromeless window — no tab strip, no address bar — so compose opens in
something that looks like the Gmail PWA rather than a tab. It is not the installed PWA: the
`Gmail.app` shim is an `app_mode_loader` that ignores a URL argument, so `open -a` activates
that window without navigating it. A fresh app window opens per `mailto:` link.

The URL carries no account selector, so Gmail uses the default account for the Chrome
profile. Do not try to pin it with an address — `/mail/u/<address>/` is not a valid
selector and Gmail answers it with *Temporary Error (404)*. Only a numeric index (`u/0`)
works there, and that follows sign-in order rather than naming a mailbox.

The script rebuilds the app when it is missing or when `mailto.sh` has changed since the last build, and sets the `mailto` binding on every run, so rerunning it is the fix when links stop opening Gmail.

Confirm the binding took:

```bash
defaults read com.apple.LaunchServices/com.apple.launchservices.secure |
  grep -B2 'LSHandlerURLScheme = mailto'
```

It should report `LSHandlerRoleAll = "so.sogamo.gmail-mailto"`. To list every claimant:

```bash
lsregister -dump |
  awk '/^[[:space:]]*path:/{p=$0; sub(/^[[:space:]]*path:[[:space:]]*/,"",p)
                            sub(/[[:space:]]*\(0x[0-9a-f]+\)$/,"",p)}
       /claimed schemes:.*mailto/{print p}' | sort -u
```

(`lsregister` lives in
`/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/`.)
Extract the path from `$0` rather than `$2`: `$2` truncates `Gmail Mailto.app` at the
space. The second `sub` drops the trailing LaunchServices id.

Test with `open mailto:test@example.com`. It should land in a Gmail compose view. Note that
`duti -x mailto` is not a check: `-x` queries file extensions, not URL schemes, and errors
out even when the scheme is bound correctly.

### Calendar

`.ics` invites and `webcal://` links open Calendar.app. The Google Calendar PWA has the same
limitation as Gmail's: no claimed schemes, no document types, so it never appears in
**Calendar.app → Settings → General → Default calendar app**. Import invites from inside
Google Calendar rather than double-clicking the file.

`Option + Shift + E` opens the Gmail PWA and `Option + Shift + C` opens the Google Calendar
PWA. Workspace 4 is where both live.

---

## 9. Route Sound Effects to the Active Output

By default macOS pins notification/alert sounds to a fixed device, so they leak out of monitor speakers when audio is on AirPods.

System Settings → Sound → set **Play sound effects through** to **Selected sound output device**.

---

## 10. Allow terminal-notifier Notifications

`status.sh`, `mic-mute.sh` and the other scripts that notify through `terminal-notifier` need notification permission. On first invocation macOS pops a permission prompt — accept it. If you missed the prompt:

System Settings → Notifications → **terminal-notifier** → enable **Allow Notifications**.

---

## 11. Enable the 1Password CLI and SSH Agent

1Password → Settings → Developer, the same on every Mac:

1. **1Password Developer** → enable **Show 1Password Developer experience** and **Record and display activity**
2. **SSH Agent** → enable **Use the SSH Agent** (or click **Set up the SSH Agent** on a fresh install). If it offers to edit `~/.ssh/config`, skip that — the stowed config already points `IdentityAgent` at 1Password's socket and includes its bookmarks file. Then under **Advanced**:
   - **Ask approval for each new** → application
   - **Remember key approval** → until 1Password quits
   - **Display key names when authorizing connections** → on. Only item titles are stored unencrypted, and seeing which key a prompt is for makes an unexpected request stand out.
   - **Generate SSH config file with bookmarked hosts** → on. 1Password writes `~/.ssh/1Password/config`, which the stowed `~/.ssh/config` includes.
   - **Open SSH URLs with** → Ghostty
3. **Developer Integrations** → enable **Integrate with 1Password CLI** and **Integrate with MCP clients**. Leave **Integrate with 1Password SDKs** and **Provision OpenShell providers** off.
4. **Watchtower** → enable **SSH keys** and **.env files**

The SSH agent serves SSH authentication keys for non-GitHub hosts (GitHub Git operations go over HTTPS via `gh`). Commit signing does not go through 1Password: `install/dotfiles/git-signing.sh` generates a per-machine, passphrase-less signing-only key (`~/.ssh/id_ed25519_git_signing`) and registers it on GitHub via `gh` (requesting the `admin:ssh_signing_key` scope if needed) so remote SSH and agent commits never block on a 1Password prompt. The CLI integration is what lets bootstrap read the ui.sh token; if it was off during bootstrap, rerun `bash install/dotfiles/uidotsh.sh`.

1Password → Settings → General → enable **Keep 1Password in the menu bar** (1Password needs it for Touch ID, Quick Access and the SSH agent too), and set **Click the icon to** → **Show the main window**. With it off, closing the main window (the red button, or Option + W) quits 1Password outright, and the next launch asks for the password again. With it on, closing only hides the window and 1Password keeps running: the menu bar icon brings the window back, and Option + Shift + / opens Quick Access (section 7).

1Password → Settings → Security → **Auto-lock** depends on the Mac:

- **Laptops**: enable **Lock when device locks or sleeps**, and set **Lock after the device is idle for** → 30 minutes. Option + Ctrl + L then locks 1Password along with the screen, as Omarchy's Super + Ctrl + L locks everything, and the idle lock covers a laptop left unlocked somewhere else.
- **Desktops that stay on, like the Mac mini**: leave **Lock when device locks or sleeps** off and the idle lock at **Never**. The machine stays home and is reached through its KVM and SSH (section 14), where re-entering the 1Password password after every screen lock costs more than it protects. Option + Ctrl + L locks the screen only.

System Settings → General → **AutoFill & Passwords** makes 1Password the only password manager macOS offers, in every app and not just the browser:

- **AutoFill Passwords and Passkeys** → on
- **AutoFill from** → **Passwords** off, **1Password** on. With both on, macOS offers two sets of suggestions and saves new passkeys to whichever one it picks.
- **Delete After Use** → on, so codes texted or emailed for sign-in don't pile up in Messages and Mail
- **Set Up Codes In** → 1Password, so setup links and QR codes for verification codes open there

macOS keeps these in storage no script can read or write, so they stay manual. `dotfiles doctor` checks the one it can see: whether 1Password's AutoFill extension is on. Reinstalling 1Password can turn it off without a word.

---

## 12. Install Supernote Partner

The companion app for the Supernote e-ink tablet. Install it from the [App Store listing](https://apps.apple.com/us/app/supernote-partner/id1494992020) (`id1494992020`).

It is absent from `Brewfile` and cannot go there. Ratta ships the macOS build through the App Store only — Windows gets a direct installer from their own servers, macOS does not — so there is no file for a cask to fetch. This is not a missing cask someone could contribute; the artifact does not exist outside Apple's distribution.

`install/macos/apps.sh` does not install it either. `sudo mas get 1494992020` (mas 7.0.0) fails with `ISErrorDomain Code=4 "Unknown Error."` even with the App Store signed in, and `mas signin` no longer works on current macOS. The first install has to be manual, so the Brewfile stays free of App Store entries.

---

## 13. Wabi, Hark, Cue and Rex (installed by bootstrap)

`install/macos/apps.sh` installs Wabi, the group AI assistant, from the Apple silicon DMG at [wabi.ai/download](https://wabi.ai/download). It refuses any build not notarized and signed by Wabi, Inc. (team `J4Q32LA8N4`). If Wabi ever changes signing identity, the script warns and skips the install; check the new identity before updating its team in `DMG_APPS`.

Homebrew has no `wabi` cask. Since a downloadable build exists, one could be contributed upstream; once it lands in `homebrew/cask`, move Wabi into the Brewfile and drop it from `apps.sh`.

Hark, the AI assistant, comes the same way, from the fixed DMG at `assets.hark.com/desktop/stable/Hark.dmg`, the file behind the download button at [hark.com/mac](https://hark.com/mac). It must be notarized and signed by Hark Labs Inc (team `QRQ2SYQCTN`), and once installed it updates itself. Homebrew has no `hark` cask yet either; when one lands in `homebrew/cask`, move Hark into the Brewfile and drop its `DMG_APPS` entry.

Cue, Manus's personal AI agents app, names each DMG by version, so the script reads its electron-updater feed (`download.cue.im/latest-mac.yml`) for the current Apple silicon DMG and checks the file against the feed's SHA-512. It must be notarized and signed by Butterfly Effect Pte. Ltd., the company behind Manus (team `5V8XDGQQB6`), and electron-updater keeps it current after that. Homebrew has no `cue` cask; the `cue` formula is an unrelated configuration language, so don't add it to the Brewfile.

The same script installs Rex, Superlogical's terminal multiplexer app, as `Rex.app`. Rex has no fixed download link, so the script takes the newest DMG from its Sparkle stable feed (`blob.superlogical.com/public/rex-app/stable/appcast.xml`), and Sparkle keeps the app current after that. `dotfiles reload` runs the script too, so a Mac set up before Rex was added gets it there. It refuses any build not notarized and signed by Superlogical, Inc. (team `AG92C3PT77`), or one whose app is no longer named `Rex.app`. If the name changes, update `REX_APPCAST` and `REX_APP` in `apps.sh` and the path in `dotfiles doctor`'s Rex check, as was done when Rex left preview, where it was `Rex Beta.app`. Homebrew's `rex` formula is an unrelated tool; don't add it to the Brewfile.

---

## 14. Reach the Mac mini's screen (GL.iNet Comet Pro)

The Mac mini's screen is reached through a GL.iNet Comet Pro (GL-RM10), a
network KVM, not through macOS Screen Sharing. Plug its HDMI into the mini's
HDMI port and its USB into one of the mini's USB ports, so it captures the
display and acts as the keyboard and mouse. Then, in its admin panel:

- Join it to the tailnet and connect to it by its Tailscale name, like the Macs.
- Leave its cloud remote access off: Tailscale already covers it, and anything
  that reaches the Comet can type on the mini.
- Keep its firmware current.

It works below macOS, so it reaches what Screen Sharing never could: the
FileVault unlock screen after a reboot or power cut, a frozen login session,
and the macOS installer. In exchange the picture is compressed video (up to
4K at 30 fps), and there's no shared clipboard. Terminal work still goes
through Tailscale SSH.

**Screen Sharing and Remote Login stay off on every Mac.** Screen Sharing
answers on every network a Mac joins, not just the tailnet, and Remote Login
(macOS's own SSH server) is redundant with Tailscale SSH. `dotfiles doctor`
flags either one if it gets turned on. Should the Comet fail, turn Screen
Sharing back on at the desk (System Settings → General → Sharing) until it's
replaced.

---

## 15. Reach the Macs from the iPhone (Rex)

The phone reaches each Mac through Rex: Rex for iOS connects to the Rex server
that runs with the Mac app, over Rex's built-in Tailscale. The phone opens the
Mac's own Rex sessions, so a tab started at the desk is there on the phone,
still running. Nothing listens on the local network, and the Tailscale app
isn't needed on either side for this. These steps are per device, since Rex
keeps them in its own settings:

1. On each Mac, in Rex → Settings → Server → Tailscale, sign in to Tailscale
   with `sebastian@sogamo.so`, the account the Macs' own Tailscale uses, set
   **Preferred Hostname** to `rex-mac-mini` or `rex-macbook`, keep **Limit
   access to your Tailscale account** on, and turn on **Serve over Tailscale**.
   The server joins the tailnet as a device of its own, beside the Mac's
   Tailscale. Its HTTPS address needs MagicDNS and HTTPS certificates on in the
   tailnet's DNS settings.
2. On the phone, install Rex from the App Store (iOS 26 or later), then sign in
   to its built-in Tailscale (Settings → Tailscale) with the same account.
3. Pair each Mac: in Rex on the Mac, Settings → Server → Pair from Another
   Device shows a QR code, as does `rex server tailscale pair` in a terminal.
   Scan it with the phone's Rex. The code holds only the address; the tailnet
   is what lets the phone in.
4. To land in herdr, set the host's startup command on the phone (Settings →
   Remote Hosts → the Mac) to `/bin/zsh -lc 'exec herdr'`. Without it the phone
   opens a shell in the Mac's Rex session.

Rex starts at login (section 3), and its server with it, so a Mac is reachable
once someone has logged in. It isn't before then, after a restart.

Every Mac also takes SSH and mosh through Tailscale SSH, which herdr uses to
reach the other Macs as saved machines (see the README's herdr plugins), and
which is there as a fallback. That side is automated: `tailscale.sh`,
`firewall.sh`, and the `mini`, `m5` and `m3` hosts in `~/.ssh/config`. The SSH rule in the tailnet
policy is `accept`, not `check`: `autogroup:member` into `autogroup:self` as
`autogroup:nonroot`, so an account reaches only its own devices, never as root,
and with no browser check. Check mode asked again every 12 hours, which herdr's
background connection to the Mac mini can't answer. Homebrew upgrades re-block
`mosh-server` in the firewall; a root daemon re-allows it on its own, and a
daily check notifies if that ever fails.

---

## 16. Install the web apps

Chrome installs a web app only by hand. Bootstrap runs `install/macos/pwas.sh`,
which opens each one not yet installed (the list is in `install/lib/pwas.sh`).
For each:

1. On its tab: ⋮ → Cast, save, and share → Install page as app.
2. In the `chrome://apps/` tab it also opens, right-click the app, tick
   **Open as window**, and set **Opening supported links** to open in the app.

Run `bash install/macos/pwas.sh` again for any added later or uninstalled;
`dotfiles doctor` names the missing ones.

## 17. Connect T3 Code

Bootstrap installs T3 Code with its background service and turns off the app's
own server, since the two can't share `~/.t3` (see the README's T3 Code). Two
steps need a person, once per machine:

1. **Sign in to T3 Connect**, so the phone and the other machines reach this
   one through T3's relay. Bootstrap offers it; otherwise, in a terminal:

   ```
   t3 up --connect
   ```

   It opens a browser to approve the sign-in, and asks before restarting the
   service, which stops any agent turn running on it.

2. **Pair the app with this machine's service.** With T3 Code open:

   ```
   t3 pair
   ```

   Open the `t3code://` link it prints (or `open` it, in single quotes, since
   zsh reads its `?` as a wildcard). T3 Code's own triage does the same if
   the app reports it can't reach a server. The pairing comes with a 30-day
   expiry, and `dotfiles doctor` warns three days before it. To renew, run
   `t3 pair` again, but don't open its link: the app already has this Mac
   saved and refuses to add it twice. Instead, in Settings → Environments →
   this Mac, add a route with the `http://127.0.0.1:…/pair#token=…` pairing
   URL it prints. Either link lasts 5 minutes.

The same two steps apply on Omarchy, after running `install/dotfiles/t3-code.sh`
there.

## 18. Confirm the setup with `dotfiles doctor`

Bootstrap ends by running it, so its list of problems is the manual steps still
left. Once the steps above are done, run it again:

```
dotfiles doctor
```

It checks everything the README's `dotfiles doctor` row lists, from Tailscale
SSH and the firewall to the LaunchAgents (work hours on laptops only) and
Screen Sharing (off on every Mac). Anything wrong
comes with the command that fixes it. `dotfiles update` and the daily run end
with it too; run it again whenever something seems off.

---

## Remaining Gaps vs Omarchy

Omarchy's desktop shell runs on [Quickshell](https://quickshell.org) and Hyprland, so a large part of it has no macOS analogue and is out of scope here: the shell process itself, the Hyprland configs, the ISO installer, pacman packaging, and the PAM fingerprint flows. Another tier is already native — Raycast covers the launcher, clipboard manager and emoji picker, and macOS provides Notification Center, Control Center and Touch ID.

What is left worth tracking:

| Omarchy | macOS |
|---|---|
| `SUPER + O` — float & pin | ✅ Option+O floats, centres and carries the window to every workspace; it isn't kept above other windows |
| `SUPER + G` — window grouping | No AeroSpace equivalent |
| `SUPER + Ctrl + F` — tiled full screen (the app goes full screen inside its tile) | No macOS equivalent: an app's full screen always takes the whole display |
| `SUPER` + left/right drag — move and resize windows with the mouse | No AeroSpace equivalent. Easy Move+Resize can add it, but was tried and dropped: it fought AeroSpace's tiling, and taking over every Option + click breaks Option-click and Option-drag in other apps (copying in Finder, downloading links in Chrome) |
| `SUPER + SHIFT + arrows` — swap window | Option+Ctrl+arrows (remapped to free Option+Shift for word selection) |
| Window position save/restore per workspace | No AeroSpace equivalent |
| `SUPER + L` / `SUPER + ALT + L` — cycle the workspace layout either way, floating included | Option+L and Option+Cmd+L toggle tiles and accordion only, so both chords do the same. AeroSpace floats windows, not workspaces: an `on-window-detected` rule with `if.workspace` floats new windows only, so moved-in ones stay tiled. Not set up, since AeroSpace can't arrange floating windows. Option+T toggles one window |
| Per-monitor independent workspaces | Aerospace handles it, less seamless |
| Bar transparency and repositioning by double-click and drag | No SketchyBar equivalent; height and position are set in `sketchybarrc` |
| Agents widget | ✅ Agents item running Omarchy's own usage collectors (`bin/omarchy-agent-usage-*`) from a sparse checkout of Omarchy pinned in `install/lib/omarchy-agents.sh`, so every agent Omarchy covers gets the same record here: plan, limits, balance and local stats (tokens, prompts, sessions). Cursor's collector is handed the keychain token it can't find on macOS, Claude Code's is handed the sign-in the CLI keeps in the login keychain (`lib/claude-collector.py`), since the `~/.claude/.credentials.json` it reads is left stale there, and Antigravity's answers its `secret-tool` lookup from the login keychain (`lib/agy-collector.py`), stubs macOS `open` beside `xdg-open`, and resolves `agy` without tripping a lazy mise shim. CLI agents that aren't installed on this Mac (only a lazy mise shim or leftover config/auth files) are skipped automatically, an agent that isn't used or signed in is left out as in Omarchy, and `sketchybar/agents.json` can still hide an installed agent in the shape of Omarchy's `providers.<id>.enabled` setting. It stays macOS-only: Omarchy keeps that setting in its own shell settings, which these dotfiles don't override. Not ported: multi-account switching and its notifications, the starter-prompt tiles, sign-in from the panel, cross-machine sync and drag to reorder. The hero line's rotating figures are two fixed rows (today, this week). SketchyBar rows have no hover tooltips, so the percentage is always shown. Right-click and the popup's start row run `dotfiles agent run --pick` in `~/Work`, as Omarchy launches the default agent |
| Microphone state indicator | ✅ Mic item, visible while muted |
| Stay-awake indicator | ✅ Stay awake item, tracks caffeinate |
| Queued reminder indicator | ✅ Timers item, for Raycast's Timers extension, which replaced the reminder script; with the count when there are several |
| Weather beside the clock | ✅ Weather item, via wttr.in; click opens the forecast in a Rex tab rather than a popup |
| Bar clicks and scrolling on workspaces, audio, clock, power and agents | ✅ Ported. The clock's middle-click timezone picker and the agents widget's subscription switch have no counterpart |
| Microphone widget: scroll for input volume | Not ported. The mic item shows only while muted, and muting here sets input volume to 0, so the first scroll tick would unmute it and hide the item under the cursor. It also bypasses the level `mic-mute.sh` restores |
| `SUPER + SHIFT + Space` — hide the bar | Not ported. Hiding SketchyBar alone leaves AeroSpace's top gap as an empty strip; reclaiming it means rewriting the gap as `fullscreen-desktop.sh` does, teaching `sync_aerospace_gap.sh` about it, and keeping the two toggles from undoing each other. Option+Ctrl+Cmd+F hides the bar with the gaps |
| Bluetooth widget: right-click toggles the radio | Not ported; needs `blueutil` |
| Display widget: scroll for brightness | Not ported. Command-line brightness tools are unreliable on Apple Silicon and reach only the built-in screen |
| Media widget (now playing) | Not ported. macOS 15.4 locked down the interface the command-line players relied on |
| Tray | Not ported; the macOS menu bar is the tray |
| Do not disturb, night light, screen recording, dictation and remote session indicators | Not ported. Focus and Night Shift state can't be read reliably without Full Disk Access or private interfaces, and macOS shows its own recording and dictation indicators. A remote session indicator wasn't attempted |
| Herdr layouts (`hdl`/`hds`/`hdlm`/`hsl`) | ✅ Ported to zsh in `stow/zsh/.config/zsh/aliases/herdr.zsh` |
| Coding agents Omarchy declares as lazy mise tools | ✅ Declared the same way in `stow/macos/.config/mise/conf.d/agents.toml`, Claude Code, Codex, OpenCode and Cursor CLI included, with Omarchy's mise settings in `omarchy.toml` beside it (its `cursor-agent` alias exposes only the launcher) |
| Omarchy's other default mise tools (`uv`, `playwright`, `ghui`, `hey-cli`, `cf`, the `basecamp` CLI) | ✅ Declared the same way in `stow/macos/.config/mise/conf.d/tools.toml`; `gh` and `hunk` stay in the Brewfile |
| Theming every tool from Omarchy's templates (`default/themed`), which retint when the theme changes | ✅ Fixed to Tokyo Night, the only theme here: Grok (`theme = "terminal"` and `terminal_theme = true` set in `~/.grok/config.toml` by `install/dotfiles/grok.sh`, the rest of that file left to Grok), Claude Code (Omarchy's template rendered into `~/.claude/themes/omarchy.json`), gum's prompts (`GUM_*` in `gum.zsh`), hunk and OpenCode follow the terminal palette. Ghostty, herdr, tmux, Neovim, btop, SketchyBar and JankyBorders already were; bat, lazygit, starship and eza use the terminal's colors. pi's theme isn't ported: it installs on first run and its settings file is its own |
| `~/Work` as the work directory, with `~/Work/tries` and `try` | ✅ `bootstrap` creates `~/Work/tries`; `try` comes from the Brewfile, initialized in zsh as Omarchy's bash init does. The public installer at dotfiles.sogamo.so (the `installer` branch) clones into `~/Work` |
| Omarchy's `h` and `mup` aliases | ✅ `h` in `herdr.zsh`, `mup` in the `mise` alias pair |
| Herdr desktop app beside the terminal herdr (Omarchy's _Install > AI_ entry, with the terminal herdr's direct keys and the Omarchy theme) | ✅ The `herdr-app` cask, `install/macos/herdr-app.sh` and `stow/macos/.config/herdr-app/`; see the README's Herdr app section |
| Per-agent accounts (`omarchy-agent-account-*`), which switch an agent between logins | Not ported. `dotfiles agent run` starts each agent with Omarchy's flags but on its single default login |
| Devin CLI and Kiro CLI | Not ported. Omarchy's mise entries download Linux builds only. Add them once mise can fetch Apple Silicon builds on demand |
| Agents updating themselves every four hours (mise `auto_update`) | ✅ By another route: on mise 2026.10.19 `auto_update` breaks how the shim calls the agent, so the `com.sogamoso.agents-update` LaunchAgent runs `mise upgrade` on the installed agents every four hours. Retry `auto_update` after a mise upgrade |
| SSH reconnect and terminal cleanup on drop | ✅ Omarchy's `ssh` wrapper, ported in `stow/zsh/.config/zsh/omarchy/fns/ssh-reconnect.zsh`: a dropped interactive session gets its mouse tracking and alternate screen disarmed and reconnects, and keepalives surface a dead link in ~45s |
| Themes generating nvim/btop/VS Code colors from one colorset | No generator. `themes/tokyo-night/colors.toml` is the palette to copy by hand into apps without a Tokyo Night theme; Slack's four colours, as Omarchy's native Slack theme sets them, are in section 6 |
| Visual theme and background switchers | No equivalent |
| `SUPER + Ctrl + A/B/N` — audio/bluetooth/network TUIs | ✅ Option+Ctrl+A/B/N → System Settings |
| `SUPER + Ctrl + D` / `P` — display and power panels | ✅ Option+Ctrl+D/P → Displays and Battery settings (Energy on a desktop Mac) |
| `SUPER + Ctrl + S` — share menu (clipboard, file or folder over LocalSend) | Option+Ctrl+S opens LocalSend itself; pick what to send there |
| `SUPER + Ctrl + X` — dictation, and holding Right Alt to talk | ✅ Right ⌘ → Granola Voice Typing, hold to talk, and Cmd+Space hands-free (Omarchy: Alt+Space). Deliberately not Superwhisper, Omarchy's default: Granola is already the meeting tool here and Voice Typing is free. Its settings are per Mac, listed in section 7. It needs a connection, so Superwhisper stays for offline, toggled with Option+Ctrl+X and with no hold key (set by `preferences.sh`) |
| `SUPER + Ctrl + Z` — screen zoom | Use macOS Accessibility zoom |
| `Shift + CapsLock` — Compose key, typing emojis from two letters (`m s` → 😄) | Not ported. macOS has no system-wide Compose key: `DefaultKeyBinding.dict` sequences only reach native Cocoa text fields, not Chrome, Electron apps or terminals. Option+Ctrl+E opens the emoji picker |
| `SUPER + C/V` — copy/paste | Cmd+C/V already works on macOS |
| `SUPER + ALT + SHIFT + F` — file manager at terminal cwd | Not mapped; `open .` in the shell does the same. A port needs `aerospace list-windows --focused --format '%{app-pid}'` plus `lsof -d cwd` (no `/proc` on macOS), and the parent-child descent misses the shell entirely under tmux or herdr |
| `SUPER + SHIFT + G` — Signal | Not mapped; Signal is not installed. Option+Shift+G opens WhatsApp, which upstream puts on `SUPER + SHIFT + ALT + G` |
| `SUPER + SHIFT + CTRL + G` — Google Messages | Not mapped; no PWA installed |
| `SUPER + SHIFT + P` — Google Photos | Not mapped; no PWA installed |
| `SUPER + SHIFT + ALT + M` — cliamp music TUI | No macOS equivalent; Spotify is on Option+Shift+M |
| `SUPER + SHIFT + ALT + A` — Grok | Option+Shift+Cmd+A opens ChatGPT instead, on purpose: it's the more used of the two, and Grok has no native Mac app. Grok is a web app from `pwas.sh`, opened from Raycast. Omarchy's Linux binding is overridden to match |

<p align="center"><img src="docs/assets/ishell-banner.svg" alt="iShell — Apple-inspired. Linux at heart." width="100%"></p>
<p align="center"><a href="https://ishell-web.vercel.app">Presentation</a> · <a href="https://ishell-web.vercel.app/try">Try it in your browser</a> · <a href="https://ishell-web.vercel.app/download">Download</a> · <a href="https://ishell-web.vercel.app/product">The story</a> · <a href="https://ishell-web.vercel.app/faq">FAQ</a></p>

# My take on a Linux desktop

I’m Ury. I’m building iShell around the desktop I want to use: a menu bar, a Dock, Finder, and small everyday apps that feel like they belong together.

This is the **public source preview** for Hyprland. It is a separate edition from my development setup, with private integrations and restricted artwork removed. It is still in development; it is not a finished desktop distribution.

<p><img src="https://ishell-web.vercel.app/assets/desktop-current-D6PkT41W.png" alt="The original iShell desktop on Ury’s setup" width="100%"></p>

*The screenshots show my development desktop. The public edition uses original iShell Dusk artwork and Lucide-based icons in place of restricted artwork, so the included icons and wallpaper differ.*

## A little look around

| Part | What’s here |
| --- | --- |
| Desktop | Menu bar, Dock, wallpaper, app search, Launchpad and window overview |
| Files & writing | Finder, TextEdit, Preview, Notes and Freeform |
| Planning | Calendar and Reminders with local stores |
| Media | Photos, Voice Memos and the music island |
| Sharing | AirDrop-style window to send and receive files with phones and PCs over LocalSend (optional daemon, see below) |
| Appearance | Light/dark appearance, accent colors, glass options and desktop widgets |

<p><img src="https://ishell-web.vercel.app/assets/finder-desktop-CQa7qO2M.png" alt="Finder on the original iShell desktop" width="100%"></p>

**Want to get a feel for it first?** [Try the browser demo](https://ishell-web.vercel.app/try). It is a smaller interactive mock with sample files, not the native shell. A real video walkthrough will be added when it is available.

## Before installing

- The current code targets an **Arch-based Linux setup with Hyprland’s Lua configuration** (`hl.*` API). Standard legacy `.conf` setups are not automatically converted. Other compositors and distributions are not validated.
- Quickshell with its Networking, Bluetooth, Wayland and Hyprland modules is required. The development host reports Quickshell 0.3.2, Hyprland 0.57.2 and Qt 6.12.1; these are source-host versions, not a tested minimum-version matrix.
- Keep a backup of your current desktop configuration. Run one desktop shell at a time to avoid duplicate menu bars, Docks and notification servers.
- The installer checks dependencies, registers launchers and prepares iShell’s config. **It does not install packages, edit your Hyprland config, or start/stop desktop processes by default.**

On an Arch-based setup, the dependencies are:

```sh
sudo pacman -S --needed quickshell hyprland python python-pillow ffmpeg grim slurp fd wl-clipboard jq glib2 libnotify cmake ninja gcc pkgconf qt6-declarative qt6-multimedia qt6-svg qt6-shadertools qt6-5compat qt6-tools inter-font
```

Some repositories may provide Quickshell under a different package name. Use the build that supplies the modules above. TextEdit builds its small Qt Quick plugin on first use. An installed Nerd Font supplies several interface glyphs; no fonts are bundled.

## Install the preview

```sh
git clone --branch v0.1.0-preview.1 --depth 1 https://github.com/uryastra-beep/iShell.git "$HOME/.local/share/ishell" && bash "$HOME/.local/share/ishell/install.sh" --no-start
```

If that directory already exists, cloning stops instead of overwriting it. Keep the checkout: the launchers run its source files.

Inspect first, if you prefer:

```sh
bash "$HOME/.local/share/ishell/install.sh" --check
bash "$HOME/.local/share/ishell/install.sh" --dry-run
```

When you are ready to switch from your existing shell:

```sh
~/.local/bin/ishell start
```

You can stop iShell with `~/.local/bin/ishell stop`. Individual apps work through the same command: `ishell finder`, `ishell textedit`, `ishell notes`, `ishell calendar`, `ishell reminders`, or `ishell settings`.

### Session integration

Installation creates `~/.config/ishell/hyprland.lua`. Review it first: it contains shortcuts, appearance rules and an autostart command. Add this line to your Hyprland Lua config only when you want that integration:

```lua
dofile(os.getenv("HOME") .. "/.config/ishell/hyprland.lua")
```

Alternatively, `bash install.sh --hypr` adds the line to an existing Lua config after making a timestamped backup. It does not reload the running compositor. Check for shortcut conflicts before enabling it.

## What stays on your machine

Settings live under `~/.config/ishell`. Notes, reminders and other app data use local stores under your data directory. The public Dock and island use iShell’s own settings file and process paths instead of replacing an Astrax configuration.

## AirDrop (first demo)

A native QML window that looks like Finder > AirDrop. It sends files to LocalSend devices (iPhone via the LocalSend app, Android, other PCs) and manages what you received. It is a first demo: it was tested on the development host with a phone, not on a clean machine.

**How it works**

1. `scripts/airdrop/receiver.py` is a small stdlib-Python daemon that speaks the LocalSend v2 protocol (HTTPS on port 53317 with a self-signed certificate, multicast discovery). It receives files into `~/Airdrop`, sends files to other devices, remembers blocked and priority devices, and exposes a private control API on the Unix socket `$XDG_RUNTIME_DIR/airdrop.sock` (mode 0600).
2. `airdrop.qml` (the window) only talks to that socket: the radar shows nearby devices, you drop or pick files and click a device to send, and the Received tab lists what arrived. Settings cover your device name, manual accept (Accept / Decline) and which devices to block or prioritise.
3. If the iShell Dynamic Island is running, the daemon writes "Receiving…", request and "received" cards to its events file. Without the island everything still works, you just get no cards.
4. To send from an iPhone without installing anything, the daemon also gives you a private `/u/<token>` URL for an iOS Shortcut ("Get Contents of URL"); the URL is shown in Settings.

**Install and use**

```sh
bash install.sh --airdrop      # installs the user service localsend-airdrop (needs python3, openssl, curl)
ishell airdrop                 # open the window (also: ishell airdrop-service status|start|stop|uninstall)
```

Open port 53317 (tcp and udp) for your LAN. Do not run the LocalSend desktop app at the same time: both want that port. Received files older than 30 days go to the trash.

Weather and other explicitly used online features may contact their providers. This is not a claim that every feature runs offline. The public edition does not bundle CoModel, the personal Siri/voice assistant, private startup/bootloader changes, personal configuration, Apple fonts, or Apple icon/wallpaper packs.

## What has been checked

- Bash syntax, Python parsing, QML parsing and relative QML imports.
- Installer dry run and installation into a temporary destination, without starting the shell.
- Default config, ten desktop launchers and shader helper files in that temporary destination.

A clean-machine installation and live compositor behavior have **not** been validated for this preview. Please include your Quickshell, Hyprland and Qt versions when reporting a problem.

## Source & credits

The interface is QML/Qt Quick with Quickshell, supporting Python and shell tools. See [CREDITS.md](CREDITS.md) for third-party code and asset provenance. The public source follows the AGPL-3.0 terms inherited from Astrax-derived code; individual third-party files retain their own license notices. iShell is an independent project, not affiliated with Apple, Hyprland or Quickshell.

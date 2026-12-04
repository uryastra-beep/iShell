# Unreleased

- AirDrop: radar redesigned to a navy Finder-style canvas (rings, spokes, glow disc, device row that scales with the window), a radar pulse every
  3 s, new devices fly in from a purple dot, chosen files float as glass bubbles round the logo and fly to the device (or sink into the logo when
  receiving, at the pace of the transfer), device profile photos, new sidebar rows and app icon. "Attach" opens the Finder as a file picker.
- AirDrop daemon: a device that is switched off is marked offline within about 16 s (was up to 3 min).
- Finder: stays resident after its window is closed (`ishell-finder --warm` starts it hidden) and can act as a picker through IPC (`finder.pick`).
- Not claimed: all of this was checked in an offscreen screen harness and with a fake daemon, not on a live compositor or with a real phone.

# v0.1.0-preview.1

First separate public source preview. Includes the shell, native apps, Dock and island source, dependency-checking installer, original public wallpaper and Lucide-based icon replacements. Private integrations and source artwork packs are excluded. This version has source and isolated-installer checks, not clean-machine or live compositor validation.

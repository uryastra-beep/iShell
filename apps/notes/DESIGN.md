# Notes visual system
## Context
Personal notes on a desktop PC in both daytime and evening lighting. Provide Light, Dark and Auto modes matching IShell, with the approved macOS Tahoe screenshots as primary layout anchors and the supplied iPhone recording for editor and popover behavior.
## Layout
Three columns: folders 220px, notes 270px, flexible editor with 36px horizontal inset and 64px toolbar. Hide folders on narrow windows; allow switching between note list and editor on compact windows. Shell supplies window controls.
## Palette
Restrained Notes yellow accent, warm neutral light sidebar, pale selected-note row, off-white editor. Dark sidebar approximately #242424 with editor #1e1e1e. iPhone format sheet measured #222222, controls #303033, yellow selection #e3aa00. Use white/black where actual Apple reference requires them. Text uses the repository Theme font fallback because SF Pro is unavailable.
## Controls
Original Apple SF Symbols from existing repo or privately studied glyph references. Native QML menus styled to match Notes. Hover/focus/pressed states; no automatic test timers in production. New empty library contains no invented personal notes.
## Motion
Short 120-180ms opacity transitions; obey ISHELL_REDUCED_MOTION. Loading uses skeletons.

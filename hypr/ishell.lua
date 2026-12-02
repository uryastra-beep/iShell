-- Compositor blur behind the menu bar's Liquid Glass capsule (style "glass").
-- Loaded by modules/MenuBar.qml with `hyprctl eval dofile(...)` (runtime only, nothing persistent),
-- the same way the macOS Dock does it. xray = false blurs the real windows behind the bar,
-- not just the wallpaper.
hl.layer_rule({
    name         = "ishell-menubar-blur",
    match        = { namespace = "^ishell-menubar$" },
    blur         = true,
    ignore_alpha = 0.05,
    xray         = false,
})

-- Same blur for the menus and popups opened from the bar (modules/PopupLayer.qml).
hl.layer_rule({
    name         = "ishell-popup-blur",
    match        = { namespace = "^ishell-popup$" },
    blur         = true,
    ignore_alpha = 0.05,
    xray         = false,
})

-- Blur behind the notification banners (modules/NotificationBanners.qml).
hl.layer_rule({
    name         = "ishell-notifications-blur",
    match        = { namespace = "^ishell-notifications$" },
    blur         = true,
    ignore_alpha = 0.05,
    xray         = false,
})

-- Blur behind the iShell Dock (modules/Dock.qml).
hl.layer_rule({
    name         = "ishell-dock-blur",
    match        = { namespace = "^ishell-dock$" },
    blur         = true,
    ignore_alpha = 0.05,
    xray         = false,
})

-- Blur behind the desktop widgets (modules/DeskWidgets.qml): the Vibrant look is the wallpaper frosted behind a white card.
hl.layer_rule({
    name         = "ishell-deskwidget-blur",
    match        = { namespace = "^ishell-deskwidget$" },
    blur         = true,
    ignore_alpha = 0.05,
    xray         = false,
})

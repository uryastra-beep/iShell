//@ pragma UseQApplication
import Quickshell
import "modules"

// IShell — entry point. Run it as its own Quickshell instance:
//   qs -p ~/Claude/iShell
ShellRoot {
    Wallpaper {}
    DeskWidgets {}
    MenuBar {}
    NotificationBanners {}
    Spotlight {}
    Launchpad {}
    MissionControl {}
    ForceQuit {}
    BtAutoConnect {}
    Dock {}
    Plugins {}
}

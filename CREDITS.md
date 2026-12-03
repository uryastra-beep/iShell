# Credits and public-edition assets

This source snapshot is maintained by Ury. Astrax-derived components carry AGPL-3.0 terms; see LICENSE. The public edition keeps third-party notices and excludes the original private reference captures and restricted source artwork.

- **Quickshell / Qt / Hyprland** are external runtime dependencies; their code and fonts are not bundled by this repository.
- **Lucide icons** replace restricted source icons at the existing asset paths. ISC license: third_party/Lucide-LICENSE.txt. PNG launcher tiles are original colored compositions using Lucide glyphs. Some SF-style filenames are retained solely for source compatibility; those files no longer contain Apple artwork.
- **iShell Dusk** is original SVG artwork in assets/wallpapers. Apple wallpapers, SF Symbols, official app-icon packs and Apple fonts are not included. You can select your own wallpaper in Settings.
- **Liquid Glass Qt Quick port:** shayann07/liquidglass, Apache-2.0. Vendored copies retain LICENSE and NOTICE under components/liquidglass and desktop/common/liquidglass. These are open-source shaders, not Apple shaders.
- **Desktop widget layout reference:** whoissaaif/desk-widgets, MIT. The native QML implementation is maintained in widgets/.
- **Design tokens and interaction references:** juanlara-aidev/macos-26-design (MIT, copyright 2026 Juan Lara) and StarKnightt/macos-web (MIT, copyright 2026 Prasenjit Nayak). Their MIT notices are retained in third_party/MIT-NOTICES.txt.
- **WhiteSur folders:** the source snapshot originally referenced the GPL-3.0 WhiteSur icon theme. Public asset paths have been replaced with Lucide glyphs.
- **Showcase images:** README images are remote screenshots of the author's development desktop on the project website. They are not the wallpaper/icon files shipped by this source edition.

Private AirDrop/CoModel/voice-assistant integrations, commercial Canopy reference materials, bootloader changes, reference images, machine-specific paths, caches and embedded Apple artwork packs are excluded. Existing fonts are resolved from the system.

## AirDrop demo
`scripts/airdrop/receiver.py` is own code that implements the open LocalSend v2 protocol (localsend.org, Apache-2.0) so iShell can talk to the LocalSend apps. It is not affiliated with LocalSend or Apple. The Finder > AirDrop look is recreated from reference screenshots.

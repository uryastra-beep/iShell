# liquidglass (vendored)

Qt Quick port of shayann07/liquidglass (https://github.com/shayann07/liquidglass, `ports/qt`), Apache-2.0: the LICENSE and NOTICE of the
port are in this folder. Not affiliated with Apple ("No Apple code, shaders or assets are used" says the project). Files are unchanged except GlassEffect.qml (the two shader URLs go through Qt.resolvedUrl, because Quickshell resolved the relative strings against the importing file) and
the compiled shaders: `qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o liquidglass.frag.qsb liquidglass.frag` (same for the .vert).
iShell uses it as the glass of its menus and popups (components/GlassPanel.qml) when Settings > Appearance > "Liquid Glass menus" is on.

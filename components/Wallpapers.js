.pragma library

// Built-in wallpapers, drawn with gradients (no image files). Used by the Wallpaper
// settings pane and by modules/Wallpaper.qml.
var builtin = [
    { id: "lavender", name: "Lavender", c0: "#1d1236", c1: "#5b3fb0", c2: "#c9a8ff", blob: "#ff7ad9" },
    { id: "aurora",   name: "Aurora",   c0: "#0e1a33", c1: "#2f6f9f", c2: "#7be0c3", blob: "#9b6bff" },
    { id: "sunset",   name: "Sunset",   c0: "#2a1745", c1: "#c4476a", c2: "#ffb066", blob: "#ffd36b" },
    { id: "ocean",    name: "Ocean",    c0: "#04202f", c1: "#0f5c97", c2: "#5cc4ff", blob: "#2de0c1" },
    { id: "graphite", name: "Graphite", c0: "#161617", c1: "#2c2c2e", c2: "#58585c", blob: "#8e8e93" }
];

// macOS wallpapers (pictures, from the opus-5-macosdemo set; Apple's artwork, personal use). Stored in assets/wallpapers.
var photos = [{ file: "iShell-Dusk.svg", name: "iShell Dusk" }];

function find(id) {
    for (var i = 0; i < builtin.length; i++) if (builtin[i].id === id) return builtin[i];
    return null;
}

// Local wall-clock schedule; blend for 30 minutes AFTER each boundary.
// Night 21:00–05:30, dawn/Sunset 05:30–08:00, Day 08:00–17:30,
// Evening 17:30–19:30, Sunset 19:30–21:00. No frame-driven animation.
function goldenGateState(minutes, reducedMotion) {
    var t = ((minutes % 1440) + 1440) % 1440;
    var starts = [330, 480, 1050, 1170, 1260];
    var phases = ["Sunset", "Day", "Evening", "Sunset", "Night"];
    var index = starts.length - 1;
    for (var i = 0; i < starts.length; i++) {
        if (t >= starts[i]) index = i;
    }
    var elapsed = (t - starts[index] + 1440) % 1440;
    var blending = !reducedMotion && elapsed < 30;
    return {
        current: "Golden-Gate-" + phases[index] + ".jpg",
        previous: blending ? "Golden-Gate-" + phases[(index + phases.length - 1) % phases.length] + ".jpg" : "",
        mix: blending ? elapsed / 30 : 1
    };
}

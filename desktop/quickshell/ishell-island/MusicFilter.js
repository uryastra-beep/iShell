// Shared by the DI and its settings. Browser identity never authorizes a website.
var defaultSites = ["spotify.com", "music.youtube.com", "tidal.com", "deezer.com", "music.apple.com", "music.amazon.com", "music.amazon.es", "music.amazon.co.uk", "music.amazon.de", "qobuz.com", "soundcloud.com", "bandcamp.com"];
var defaultApps = ["spotify", "com.spotify.client", "youtube music", "youtube-music", "ytmusic", "tidal", "tidal-hifi", "com.mastermindzh.tidal-hifi", "deezer", "dev.aunetx.deezer", "vortex", "lollypop", "org.gnome.lollypop", "rhythmbox", "org.gnome.rhythmbox", "elisa", "org.kde.elisa", "amberol", "io.bassi.amberol", "tauon", "com.github.taiko2k.tauonmb", "strawberry", "org.strawberrymusicplayer.strawberry", "clementine", "cantata", "audacious", "io.github.audacious", "quodlibet", "io.github.quodlibet.quodlibet"];

function appId(value) {
    return String(value || "").trim().toLowerCase().replace(/^org\.mpris\.mediaplayer2\./, "").replace(/\.desktop$/, "");
}
function siteHost(value) {
    var text = String(value || "").trim().toLowerCase();
    if (!text || /[\s@*\\]/.test(text)) return "";
    if (/^[a-z][a-z0-9+.-]*:\/\//.test(text) && !/^https?:\/\//.test(text)) return "";
    text = text.replace(/^https?:\/\//, "").split(/[/?#]/)[0].replace(/:\d+$/, "").replace(/\.$/, "");
    if (text.length > 253 || text.indexOf(".") < 0) return "";
    var labels = text.split(".");
    for (var i = 0; i < labels.length; i++)
        if (!/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(labels[i])) return "";
    return text;
}
function entries(value) { return Array.isArray(value) ? value : []; }
function siteAllowed(url, extra) {
    // Only actual web track URLs qualify, never artwork URLs or track titles.
    if (!/^https?:\/\//i.test(String(url || ""))) return false;
    var host = siteHost(url), sites = defaultSites.concat(entries(extra));
    if (!host) return false;
    for (var i = 0; i < sites.length; i++) {
        var domain = siteHost(sites[i]);
        if (domain && (host === domain || host.endsWith("." + domain))) return true;
    }
    return false;
}
function isBrowser(value) {
    return /(^|[. _-])(brave|chromium|chrome|firefox|librewolf|vivaldi|opera|edge|zen|floorp)([. _-]|$)/.test(appId(value));
}
function allowed(player, cfg) {
    if (!player) return false;
    cfg = cfg || {};
    var metadata = player.metadata || {}, url = String(metadata["xesam:url"] || "");
    var ids = [appId(player.desktopEntry), appId(player.identity), appId(player.dbusName)];
    var apps = defaultApps.concat(entries(cfg.musicExtraApps)).map(appId);
    // Dedicated Electron music apps can publish a generic Chromium bus name.
    // An explicit music desktop ID identifies the app; a browser name never does.
    if (ids[0] && !isBrowser(ids[0]) && apps.indexOf(ids[0]) >= 0) return true;
    // A browser on youtube.com must not pass because its name resembles a music app.
    if (ids.some(isBrowser)) return siteAllowed(url, cfg.musicExtraSites);
    if (siteAllowed(url, cfg.musicExtraSites)) return true;
    for (var i = 0; i < ids.length; i++) {
        if (!ids[i]) continue;
        for (var j = 0; j < apps.length; j++) {
            if (!apps[j]) continue;
            if (ids[i] === apps[j] || ids[i].startsWith(apps[j] + ".instance") || ids[i].startsWith(apps[j] + "-instance")) return true;
        }
    }
    return false;
}
function select(players, cfg) {
    var fallback = null;
    for (var i = 0; i < players.length; i++) {
        if (!allowed(players[i], cfg)) continue;
        if (players[i].isPlaying) return players[i];
        if (!fallback || (!fallback.trackTitle && players[i].trackTitle)) fallback = players[i];
    }
    return fallback;
}

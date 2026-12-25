// Only dedicated music services and music players start with lyrics enabled.
var labels = {
    spotify: "Spotify", youtubeMusic: "YouTube Music", soundcloud: "SoundCloud",
    appleMusic: "Apple Music", tidal: "TIDAL", deezer: "Deezer",
    musicApps: "Other music apps", browser: "Browser", other: "Other players"
}

function isMusic(key) {
    return key !== "browser" && key !== "other"
}

function configure(settings) {
    // The old menu saved every switch as "on" even on unrelated settings
    // changes. Migrate that default profile and retain custom choices.
    const sites = ["youtube", "tiktok", "instagram", "twitch"]
    const oldDefaults = sites.concat(["spotify", "youtubeMusic", "soundcloud", "browser", "other"])
        .every(key => settings[key] === "on")
    for (const key of sites) delete settings[key]
    for (const key of Object.keys(labels)) {
        if (oldDefaults || (settings[key] !== "on" && settings[key] !== "off"))
            settings[key] = isMusic(key) ? "on" : "off"
    }
    return settings
}

function host(url) {
    const match = /^https?:\/\/([^/:?#]+)/.exec(url)
    return match ? match[1] : ""
}

function domain(name, suffix) {
    return name === suffix || name.endsWith("." + suffix)
}

function identify(player) {
    if (!player) return "other"
    const meta = player.metadata || {}
    const app = [player.identity, player.desktopEntry, player.dbusName].join(" ").toLowerCase()
    const page = String(meta["xesam:url"] || "").toLowerCase()
    const site = host(page)
    if (page.startsWith("spotify:") || domain(site, "spotify.com")) return "spotify"
    if (domain(site, "music.youtube.com")) return "youtubeMusic"
    if (domain(site, "soundcloud.com")) return "soundcloud"
    if (domain(site, "music.apple.com")) return "appleMusic"
    if (domain(site, "tidal.com")) return "tidal"
    if (domain(site, "deezer.com")) return "deezer"
    if (domain(site, "qobuz.com") || domain(site, "bandcamp.com") || /^music\.amazon\.[a-z]{2,3}(?:\.[a-z]{2})?$/.test(site))
        return "musicApps"

    // Native clients may publish a CDN URL or no URL at all.
    if (/spotify|spotube/.test(app)) return "spotify"
    if (/youtube[ ._-]*music|ytmusic|ytmdesktop/.test(app)) return "youtubeMusic"
    if (/soundcloud/.test(app)) return "soundcloud"
    if (/apple[ ._-]*music|\bcider\b/.test(app)) return "appleMusic"
    if (/\btidal\b|tidal-hifi/.test(app)) return "tidal"
    if (/deezer/.test(app)) return "deezer"
    if (/\b(elisa|rhythmbox|strawberry|clementine|audacious|amberol|lollypop|quodlibet|mpd|qobuz)\b|amazon[ ._-]*music/.test(app))
        return "musicApps"

    // A page URL outranks artwork left over from another tab. In particular
    // ordinary YouTube and YouTube Music share the same thumbnail host.
    if (site) return "browser"
    const image = host(String(meta["mpris:artUrl"] || player.trackArtUrl || "").toLowerCase())
    if (domain(image, "scdn.co")) return "spotify"
    if (domain(image, "sndcdn.com")) return "soundcloud"
    if (domain(image, "ytimg.com") || /firefox|chrom|brave|vivaldi|helium|opera|edge|zen.browser|librewolf|browser|youtube|twitch|tiktok|instagram/.test(app))
        return "browser"
    return "other"
}

// Keep the independent transport bar usable if only disabled sources play.
// Prefer enabled music over a browser playing at the same time.
function playingPlayer(players, settings) {
    let best = null, bestRank = -1
    for (let i = 0; i < players.length; i++) {
        const player = players[i]
        if (!player.isPlaying) continue
        const key = identify(player)
        const rank = settings[key] !== "on" ? 0 : key === "spotify" ? 3 : isMusic(key) ? 2 : 1
        if (rank > bestRank) {
            bestRank = rank
            best = player
        }
    }
    return best
}

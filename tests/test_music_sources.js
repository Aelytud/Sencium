const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
const sources = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/Sources.js"), "utf8"), sources)
const media = (url, image = "") => ({
    identity: "Firefox", metadata: {"xesam:url": url, "mpris:artUrl": image}
})
for (const [player, expected] of [
    [{identity: "Spotify"}, "spotify"],
    [media("spotify:track:123"), "spotify"],
    [media("https://open.spotify.com/track/123"), "spotify"],
    [media("https://music.youtube.com/watch?v=1", "https://i.ytimg.com/a"), "youtubeMusic"],
    [{desktopEntry: "com.github.th_ch.youtube_music"}, "youtubeMusic"],
    [{identity: "YouTube Music Desktop App"}, "youtubeMusic"],
    [media("https://m.youtube.com/shorts/1"), "browser"],
    [media("https://youtu.be/1"), "browser"],
    [media("https://www.tiktok.com/video/1"), "browser"],
    [media("https://instagram.com/reel/1"), "browser"],
    [media("", "https://scontent.cdninstagram.com/a"), "browser"],
    [media("", "https://i.ytimg.com/vi/1"), "browser"],
    [media("", "https://i.scdn.co/image/1"), "spotify"],
    [media("https://www.youtube.com/watch?v=1", "https://i.scdn.co/image/1"), "browser"],
    [media("https://soundcloud.com/test"), "soundcloud"],
    [media("https://www.twitch.tv/test"), "browser"],
    [media("https://music.apple.com/ch/album/1"), "appleMusic"],
    [{identity: "Cider"}, "appleMusic"],
    [media("https://listen.tidal.com/track/1"), "tidal"],
    [{identity: "TIDAL Hi-Fi"}, "tidal"],
    [media("https://www.deezer.com/en/track/1"), "deezer"],
    [{desktopEntry: "org.kde.elisa"}, "musicApps"],
    [{dbusName: "org.mpris.MediaPlayer2.rhythmbox"}, "musicApps"],
    [media("https://music.amazon.de/albums/1"), "musicApps"],
    [media("https://notspotify.com/?url=music.youtube.com"), "browser"],
    [media("https://music.youtube.com.example.com"), "browser"],
    [media(""), "browser"],
    [{identity: "mpv", metadata: {"xesam:url": "file:///music/a.mp3"}}, "other"]
]) {
    assert.equal(sources.identify(player), expected)
    assert.ok(sources.labels[expected])
}

const defaults = sources.configure({})
for (const key of ["spotify", "youtubeMusic", "soundcloud", "tidal", "deezer", "appleMusic", "musicApps"])
    assert.equal(defaults[key], "on")
assert.equal(defaults.browser, "off")
assert.equal(defaults.other, "off")
const old = {spotify: "on", youtubeMusic: "on", soundcloud: "on", youtube: "on",
             instagram: "on", tiktok: "on", twitch: "on", browser: "on", other: "on"}
assert.deepEqual(sources.configure({...old}), defaults)
const custom = sources.configure({...old, soundcloud: "off", browser: "off", other: "off", offset: 0.3})
assert.deepEqual(custom, {...defaults, soundcloud: "off", offset: 0.3})
for (const site of ["youtube", "instagram", "tiktok", "twitch"])
    assert.ok(!(site in sources.labels) && !(site in custom))
const optIn = sources.configure({...defaults, browser: "on", other: "on"})
assert.equal(optIn.browser, "on")
assert.equal(optIn.other, "on")

const video = {...media("https://youtube.com/watch?v=1"), isPlaying: true}
const music = {...media("https://music.youtube.com/watch?v=2"), isPlaying: true}
const spotify = {identity: "Spotify", isPlaying: true}
assert.equal(sources.playingPlayer([video, music], defaults), music)
assert.equal(sources.playingPlayer([video, music], optIn), music)
assert.equal(sources.playingPlayer([video, music, spotify], defaults), spotify)
assert.equal(sources.playingPlayer([spotify, music], {...defaults, spotify: "off"}), music)
assert.equal(sources.playingPlayer([video], defaults), video)
music.isPlaying = video.isPlaying = false
assert.equal(sources.playingPlayer([video, music], defaults), null)
assert.equal(sources.playingPlayer([], defaults), null)

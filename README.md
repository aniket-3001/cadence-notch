# Cadence

A focus companion that lives in your MacBook's notch: a Pomodoro timer, calm background sounds and music controls, all one hover away.

Cadence is free and open source (GPL-3.0). It is built on top of two great open-source projects (see [Credits](#credits)).

> **Status:** early. It builds and runs, but it has had very little testing. Expect rough edges.

## Features

**Focus tab** (new in Cadence)
- Pomodoro timer with 25/5 and 50/10 presets and a long break after every few rounds
- Start, pause, resume, skip and reset
- Chimes when a focus session or a break ends (macOS system sounds)
- Background sounds to focus to (rain and forest recordings, plus brown, pink and white noise), played only during focus phases, with a volume slider
- Daily stats: focus time and completed sessions
- Optional "Music" toggle: plays whatever you listen to while you focus and pauses it on breaks

**Radio tab** (new in Cadence)
- Play internet radio right from the notch, with no Spotify or YouTube Music needed
- Search thousands of stations, or tap a style: lo-fi, ambient, chill, jazz, classical, piano
- Shows the track that's playing, and keeps a list of favorite stations
- Station data comes from the free, open [Radio Browser](https://www.radio-browser.info) directory

**Songs tab** (new in Cadence)
- Search for a song or artist from the notch (the search-icon tab) and tap a result to play it. Pick a source at the top: **YT Search** (all of YouTube Music), **YT Library** (your own YouTube Music library) or **Apple Library** (your Music app library)
- Plays in your YouTube Music app (the Chrome app from music.youtube.com), or in your browser if that isn't installed
- The tab opens on whatever you're already listening to (YouTube Music or Apple Music), so you can add to it without switching. If nothing is playing it opens on the source you used last, and starting a song in one source pauses the other
- Cadence only searches and starts the song. The music itself plays in YouTube Music
- The **Apple Library** source searches only songs already in your Music library, and plays them in the Music app without bringing it to the front. It can't start songs from the wider Apple Music catalog: Apple only allows that for apps with a paid developer account. The first time, macOS asks whether Cadence may control Music
- The **YT Library** source lists your own YouTube Music library: Liked, Saved songs and Playlists. Type in the box to narrow the list, tap a playlist to open it, tap a song to play it. It reads the list from the YouTube Music page you are already signed in to in Chrome, so Cadence needs no sign-in, but it needs Chrome's "Allow JavaScript from Apple Events" and an open YouTube Music window (play any song once). The data stays on your Mac. Lists are capped at about 600 songs, and downloads aren't included because the web player has none
- Spotify isn't supported: its search needs a login through a developer app of your own
- The first time you play a song, macOS may ask whether Cadence's helper can control Google Chrome. Allow it and the next song switches instantly in the same window. If you decline, songs still play, but the YouTube Music window is closed and reopened each time
- Optional, for no window flash at all: in Chrome, turn on View → Developer → Allow JavaScript from Apple Events. Cadence then switches songs inside the already-open YouTube Music page, so nothing comes to the front. That setting lets scripts on your Mac (each one approved by macOS) run code in Chrome pages, so leave it off if you'd rather not. Without it, switching still works, with a brief flash of the window

### How the Songs tab works, and where it can break

- **Searching needs no sign-in.** Cadence asks the same public search service that the logged-out music.youtube.com website uses, and shows the results. It never touches your YouTube account, cookies or playlists, and it can't see your library or recommendations.
- **Playing uses your own app.** Cadence doesn't play any audio itself. It hands the song to your YouTube Music app (the Chrome app you already signed in to), so your account, Premium and ads work as they normally do.
- **It is not an official API.** YouTube publishes no public search API for this, so Cadence relies on the website's own. YouTube can change or block it at any time, and then search would stop until Cadence is updated. Check YouTube's terms yourself if that matters to you.
- **Switching songs relies on YouTube Music's internals.** With Chrome's scripting allowed, Cadence sends the page an internal navigation event. If YouTube renames it, Cadence checks that the page didn't move and falls back to reloading the window with the new song (a brief flash).
- **A paused app can hold the "now playing" place.** macOS lists one app as now playing. If Music or another app is left paused while YouTube Music plays, the notch could show the wrong one. With Chrome's scripting allowed, Cadence pauses YouTube Music for a third of a second and resumes it, which makes macOS list it again (at most once every 30 seconds, and only when YouTube Music is really playing). Without that setting, the notch may keep showing the paused app.
- **Chrome only.** It needs the YouTube Music Chrome app. Other browsers' apps aren't supported. Without the app, songs open in a new browser tab each time.
- **Timing-based.** Hiding the window and handing the keyboard back depend on timing and on detecting that audio started. On a slow connection or a busy Mac the window may stay visible a bit longer.
- **Songs that can't play.** Search shows what YouTube lists, and Cadence can't tell in advance if a result is blocked in your region or removed.
- **Lightly tested.** This was built and tried on one Mac (macOS 27) and has no automated tests.

**Everything from Boring Notch**
- Now-playing controls for Apple Music and Spotify, with album art
- A file shelf, calendar view, camera mirror, and battery and volume HUDs in the notch
- Also meant to work on Macs without a notch (inherited from Boring Notch, not yet tested in Cadence)

## Install

There are no prebuilt downloads yet, so build it from source.

**Requirements:** macOS 14 Sonoma or later, Xcode 16 or later.

```bash
git clone https://github.com/aniket-3001/cadence-notch.git
cd cadence-notch
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Release \
  -derivedDataPath build CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" \
  ENABLE_HARDENED_RUNTIME=NO CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build
cp -R build/Build/Products/Release/Cadence.app /Applications/
```

Then open **Cadence** from Spotlight or `/Applications`.

Build with signing on, as above. Do not add `CODE_SIGNING_ALLOWED=NO`: that strips the app's entitlements, including the macOS sandbox, so the app would run with full access to your files.

The app is not notarized by Apple (that needs a paid developer account), so macOS may warn about an unidentified developer on the first launch. If you built it yourself, you can open it with right-click → Open.

Cadence does not check for updates. To update, pull the latest code and build again.

## Usage

Hover over the notch (or click it) to open it, then pick the **Focus** tab. Press **Start** to begin a session. Choose a preset and a background sound from the menus under the buttons.

Cadence may ask for permission to control Music or Spotify, to read your calendar, or to use the camera. All of these are optional. Allow only what you want.

## Privacy

Cadence has no analytics or accounts. Its network requests are:

- **Radio:** station searches go to [Radio Browser](https://www.radio-browser.info) (your search text and a "Cadence" user-agent), and starting a station sends that station's id there so the directory can rank popular stations. The audio itself streams straight from the station, and the track title is read from the same stream.
- **Songs:** searches go to YouTube Music's public web search (your search text and a "Cadence" user-agent; no account or cookie). This is not an official API, so it could stop working. Picking a result opens it in your YouTube Music app.
- **YouTube Music cover art:** macOS only passes on a small (120-pixel) cover, so when YouTube Music is playing and Chrome's "Allow JavaScript from Apple Events" is on, Cadence reads the cover's address from the page and downloads the sharper 544-pixel version from Google's image server (a plain request, nothing about you is sent). Without that setting the small cover is used.
- **Lyrics:** a lookup on [lrclib.net](https://lrclib.net) that sends the song title and artist, only when lyrics are shown.
- **Music visualizer:** the default animation is downloaded from lottiefiles.com when it is shown (a plain request, nothing about you is sent).

## Security

- **Sandboxed.** The app runs in the macOS App Sandbox. It can use the network, but it cannot read your files except ones you pick, and it asks before using the camera or calendar.
- **No secrets and no accounts.** No API keys or tokens are in the code, and Cadence stores nothing about you outside your own Mac (settings and favorites are kept in the app's container).
- **No auto-update.** The updater is removed, so nothing replaces the app behind your back.
- **Known trade-offs.** The notch uses private macOS window APIs (as Boring Notch does), the helper that runs outside the sandbox handles screen and keyboard brightness and opens YouTube Music songs (it only opens `music.youtube.com/watch?v=<song id>`, and may ask to control Chrome for that), and the app allows plain `http` because many radio stations only offer it. Builds from source are signed ad-hoc and are not notarized.

To report a problem, see [SECURITY.md](SECURITY.md).

## Credits

Cadence would not exist without:

- **[Boring Notch](https://github.com/TheBoredTeam/boring.notch)** by TheBoredTeam and contributors (GPL-3.0). Cadence is a fork of it. The notch window, music controls, shelf, settings and most of the app come from Boring Notch.
- **[Oak](https://github.com/jellydn/oak)** by Dung Huynh Duc (MIT). The Pomodoro cycle, timer and noise-generation design in `boringNotch/focus` are adapted from Oak.

The rain and forest recordings are CC0 (public domain); their sources are listed in [`boringNotch/focus/Sounds/SOURCES.md`](boringNotch/focus/Sounds/SOURCES.md).

Both projects' licences, and those of the libraries they use, are in [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES) and [`LICENSE`](LICENSE). Cadence is not affiliated with or endorsed by either project.

## Roadmap

- Play your own music files, with no other app
- More recorded ambient sounds (café, lofi) from freely licensed sources
- Desktop notifications when a session ends
- Custom timer lengths
- Tests for the timer logic

## License

GPL-3.0. See [`LICENSE`](LICENSE). Because Cadence is built on Boring Notch, any copy you distribute must also be GPL-3.0 with its source available.

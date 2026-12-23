# Notchy: design

A notch-shaped bar at the top centre of the screen. Point at it and it opens into one page: media and the file shelf are always there; calendar, clipboard and settings open from buttons on the right.

## Requirements
- Media: cover, title, play/pause, skip, seek, system volume.
- Which media shows: anything playing outside Spotify comes first, otherwise Spotify. A video paused while on screen stays until Spotify plays.
- Calendar: each day's Google events, read-only.
- Clipboard: text, images and files for 1/2/4/8/16/30 hours, stored on this Mac only. Skips data marked as secret.
- File shelf: stores only file locations. Files stay in place until dragged out, and Finder does the move or copy, not the app.
- Languages: Thai and English, switched in the app. Both texts sit side by side in the code as `L("ไทย", "English")`.

## Choices
- Swift with AppKit and SwiftUI. Electron is heavy and does not support moving files by drag well.
- Reading media goes through MediaRemote. Since macOS 15.4 only system programs may read it, so `Helper/nowplaying.m` is loaded into `/usr/bin/perl`. Play, pause and seek can be sent from the app itself. All of this is private Apple API and may change with macOS updates.
- Clipboard: macOS asks before an app reads it, so the app reads nothing until the user allows it.
- Spotify: AppleScript in a separate `osascript` process, so a waiting permission prompt never freezes the bar. No account login.
- Calendar: EventKit, using accounts added in macOS, instead of calling Google's API. No client ID is needed and no token is stored.
- Glass: the top rim of the Liquid Glass is pushed off-screen, so the bar looks attached to the edge.
- Own colours: three sliders on the settings page instead of the macOS colour picker, because the panel closes when the pointer leaves it. Brightness stops at the point where white text would get hard to read on the solid panel (contrast below 4.5:1). On glass the text keeps its shadow, as with the other themes.
- Open size: changes while the slider is dragged. The slider moves along with the panel, so the size is worked out from where the pointer is on the screen. The window stays at its largest until the slider is let go, which keeps the panel steady.
- Releases: built in a fresh clone with `UNIVERSAL=1 SIGN_IDENTITY=- ./build.sh`, then zipped with `ditto -c -k --keepParent`. Signed ad-hoc, because a development certificate contains the developer's name and does not stop macOS from blocking a download. Only notarization does, and that needs Apple's paid developer programme.
- Name: the app was called NotchHub up to 2.1. The bundle ID (`local.notchhub.app`) and the data folder keep that name, so settings, permissions and history carry over.

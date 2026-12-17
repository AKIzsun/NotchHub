# NotchHub

English · [ไทย](README.th.md)

A macOS app that lives in a notch at the top centre of the screen. Point at it and it opens. Works on Macs with or without a camera notch.

## Features

Everything is on one page: media at the top, a large file shelf below, and the functions down the right side. Press the open function again to hide its column.

- **Media:** shows Spotify by default and switches to YouTube or anything else while it is playing. Cover, title, play/pause, skip, seek and system volume, plus shuffle and repeat for the Spotify app.
- **File shelf:** drop files or images to park them, then drag them out to as many places as you like. Hold Option to copy instead of move.
- **Calendar:** each day's Google Calendar events in a week strip (read-only). Click an event to open that day in Google Calendar.
- **Clipboard:** keeps text, images and files from the last 1, 2, 4, 8, 16 or 30 hours, on this Mac only.
- **Languages:** English and Thai, in Settings > General.
- **Looks:** Liquid Glass with adjustable clarity, 9 colour themes including one that matches the cover, and adjustable sizes.

## Build and install

You need macOS 14 or later and the Command Line Tools with the macOS 26 SDK or later (`xcode-select --install`). Xcode is not needed.
Liquid Glass needs macOS 26; older versions get an ordinary blur.

```bash
./build.sh
```

Then move `build/NotchHub.app` to Applications and open it.

The script signs the app with the Apple Development certificate on your Mac. Without one it signs ad-hoc, and macOS asks for permissions again after every build.

Run the tests:

```bash
./test.sh
```

## Connect Google Calendar

1. Add your Google account in System Settings > Internet Accounts and turn on Calendars.
2. Press Connect in NotchHub's calendar column and allow full calendar access.

Choose which accounts to show in Settings > Calendar.

## Permissions macOS may ask for

- **Clipboard (Paste from Other Apps):** to keep clipboard history
- **Calendars:** to read events, when you connect the calendar
- **Automation > Spotify:** when you connect Spotify in Settings

## Limits

- Reading and controlling media uses MediaRemote, a private Apple API. A macOS update may break it, and the app cannot go on the App Store.
- When Spotify is connected, covers are downloaded from Spotify's servers. Apart from that the app sends nothing off the Mac.
- New Google events appear when macOS next syncs the calendar, not instantly.

See [DESIGN.md](DESIGN.md) for how it is built.

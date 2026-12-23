# Notchy

English · [ไทย](README.th.md)

A macOS app that lives in a notch at the top centre of the screen. Point at it and it opens. Works on Macs with or without a camera notch.

## Features

Everything is on one page: media at the top, a large file shelf below, and the functions down the right side. Press the open function again to hide its column.

- **Media:** shows Spotify by default and switches to YouTube or anything else while it is playing. Cover, title, play/pause, skip, seek and system volume, plus shuffle and repeat for the Spotify app.
- **File shelf:** drop files or images to park them, then drag them out to as many places as you like. Hold Option to copy instead of move.
- **Calendar:** each day's Google Calendar events in a week strip (read-only). Click an event to open that day in Google Calendar.
- **Clipboard:** keeps text, images and files from the last 1, 2, 4, 8, 16 or 30 hours, on this Mac only.
- **Languages:** English and Thai, in Settings > General.
- **Looks:** Liquid Glass with adjustable clarity, 9 colour themes including one that matches the cover, your own mixed colours with room to save 12, and adjustable sizes.

## Install on a MacBook

For Macs with Apple silicon or Intel and macOS 14 or later. Liquid Glass needs macOS 26; older versions get an ordinary blur.

1. Download **Notchy.zip** from the [latest release](https://github.com/AKIzsun/Notchy/releases/latest), under Assets.
2. Open the zip and drag **Notchy** to your **Applications** folder. Safari may have opened the zip for you already.
3. Open **Terminal**, paste this line and press Return:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Notchy.app
   ```

   macOS blocks downloaded apps that Apple has not checked, and Notchy has not been. This line lifts the block for this one app. Use it only for a copy from this page.
4. Open Notchy from Applications. There is no Dock icon. A small bar appears at the top centre of the screen; point at it and it opens.

To start it with your Mac, press the gear and turn on General > Open at login.

**Without Terminal:** open Notchy once and press Done on the warning, not Move to Trash. Then go to System Settings > Privacy & Security, scroll down and press Open Anyway. The button stays for about an hour. If the music area does not work afterwards, use the line above.

## Connect Google Calendar

1. Add your Google account in System Settings > Internet Accounts and turn on Calendars.
2. Press Connect in Notchy's calendar column and allow full calendar access.

Choose which accounts to show in Settings > Calendar.

## Permissions macOS may ask for

- **Clipboard (Paste from Other Apps):** to keep clipboard history. Press Open Settings in the clipboard column and choose Allow.
- **Calendars:** to read events, when you connect the calendar
- **Automation > Spotify:** when you connect Spotify in Settings

## Update or remove

Quit first: press the gear, then General > Quit Notchy.

- **Update:** repeat the install steps and replace the old copy. macOS may ask for the permissions again. If you still have NotchHub, this app's old name, quit it and delete it from Applications. Notchy keeps its settings and history.
- **Remove:** before you quit, drag anything you still need off the shelf. Images from web pages and files from some apps may exist only there. Then delete Notchy from Applications, and the folder `~/Library/Application Support/NotchHub`, which holds those files and the clipboard history. The folder still has the app's old name.

## Build from source

You need the Command Line Tools with the macOS 26 SDK (`xcode-select --install`). Xcode is not needed.

```bash
git clone https://github.com/AKIzsun/Notchy.git
cd Notchy
./build.sh
```

Then move `build/Notchy.app` to Applications and open it. macOS does not block apps built on the same Mac.

The script signs the app with the Apple Development certificate on your Mac. Without one it signs ad-hoc, and macOS asks for permissions again after every build.

Run the tests:

```bash
./test.sh
```

## Limits

- Reading and controlling media uses MediaRemote, a private Apple API. A macOS update may break it, and the app cannot go on the App Store.
- When Spotify is connected, covers are downloaded from Spotify's servers. Apart from that the app sends nothing off the Mac.
- New Google events appear when macOS next syncs the calendar, not instantly.

See [DESIGN.md](DESIGN.md) for how it is built.

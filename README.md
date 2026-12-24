<p align="center">
  <a href="https://luissantra.github.io/glup/">
    <img src="docs/images/social.png" alt="Glup. Your Mac has a hole: it is in the notch, drop files, images or text there and pick them up wherever you need them">
  </a>
</p>

<h1 align="center">Glup</h1>

<p align="center">
  <a href="https://github.com/Luissantra/glup/releases/latest"><img src="https://img.shields.io/github/v/release/Luissantra/glup?label=version&color=5438db" alt="Latest version"></a>
  <img src="https://img.shields.io/badge/macOS-15%20or%20later-17151f?logo=apple" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Swift-6-f05138?logo=swift&logoColor=white" alt="Swift 6">
  <a href="https://github.com/Luissantra/glup/actions/workflows/tests.yml"><img src="https://github.com/Luissantra/glup/actions/workflows/tests.yml/badge.svg?branch=main" alt="Test status"></a>
</p>

<p align="center">
  <a href="https://github.com/Luissantra/glup/releases/latest/download/Glup.dmg"><strong>Download for macOS</strong></a>
  &nbsp;·&nbsp;
  <a href="https://luissantra.github.io/glup/"><strong>Try it on the web</strong></a>
</p>

Dragging a file to a full screen app means crossing your Mac without letting go of the button.
With Glup you drop it on the notch, switch apps with your hands free and pick it up there.

<p align="center">
  <img src="docs/images/demo.gif" width="720" alt="Two images go into the notch, which stretches toward them and swallows them; then it opens and one comes back out">
</p>

## What it does

- **Keeps what you drop.** Drag something toward the notch: it stretches toward it and swallows it.
- **Comes to you when the notch is far.** Shake what you are dragging and a white drop opens next to the pointer: let go over it and what you were carrying shows up in the notch.
- **Gives it back wherever you want.** Rest the pointer on the notch, it opens, and you drag each thing to its destination.
- **Keeps groups together.** Several files dropped at once go in and out as one.
- **Lets you change your mind.** `⌘Z` brings back what you discarded, what the limit pushed out or what you dropped in the wrong app.
- **Takes your screenshots**, if you turn it on: they come in by themselves, all in one slot.
- **Works with the keyboard.** `⌥ Space` opens it, `⌘V` pastes into it and `Return` copies the selection.
- **Keeps the last 5 items**, or up to 20 if you like, across restarts too.
- **Fits your screen.** On MacBook Pros with Dynamic Island the drop comes out of the island; on displays without a notch, out of the top edge of the screen.
- **Speaks English and Spanish**, following your Mac's language.

## Install

You need macOS 15 or later and a Mac with Apple Silicon.

1. Download [`Glup.dmg`](https://github.com/Luissantra/glup/releases/latest/download/Glup.dmg), open it and drag Glup to Applications.
2. Open Glup and close the warning, without moving the app to the Trash.
3. Go to System Settings > Privacy & Security, scroll down to the message about Glup and click **Open Anyway**.

> [!NOTE]
> The warning appears because the app is not notarized by Apple.
> You only need to do this the first time.

Glup does not show up in the Dock: it lives in the notch and the menu bar.

## Use

| To | Do this |
|---|---|
| Save | Drag toward the notch and drop |
| Save from far away | Shake while dragging and let go over the drop that opens; shake again to close it |
| Open | Rest the pointer on the notch, or press `⌥ Space` |
| Take out | Drag the thumbnail away |
| Move | `←` `→` |
| Open a group | Click, or `↓`; `↑` or `Esc` to go back |
| Copy and close | `Return` |
| Save the clipboard | `⌘V` with the pile open |
| Save from the Finder or a selected text | Right-click, Services, Send to Glup |
| Take out several | `⌘`-click each one, or `⌘A`, and drag any of them |
| Share, AirDrop or show in the Finder | Right-click on the thumbnail |
| Discard | `⌫` |
| Undo and redo | `⌘Z` and `⇧⌘Z`, until you quit Glup |
| Settings | Menu bar icon, right-click on the open notch, or open Glup again |

In Settings you can change:

- **General:** whether it opens at login, the menu bar icon, which displays it appears on and a link to the latest version.
- **Opening:** the shortcut, whether it opens on hover and after how long, and whether the notch leans toward the pointer.
- **Pile:** the item limit, whether what you take out stays, emptying it, whether screenshots come in by themselves, and what opens when you shake: a white or black drop, a mesh, a black hole or nothing.
- **Appearance:** the color and intensity of the glow, and the counter.
- **Size and distances:** how big the notch is, at rest and open, and from how far it reacts to what you drag and to the pointer.

## Privacy

- **Offline.** The app is sandboxed and does not ask for network access, so macOS would block any attempt to connect.
  "Check for Updates" opens the releases page in your browser.
- **No copies of your files.** Glup only remembers where they are.
  Pasted images and text, and attachments coming from apps such as Mail or Photos, have no original on disk: they are stored in the app's folder.
- **Only the folder you choose.** To take your screenshots, Glup asks once for the folder where macOS saves them, and can only read it.

You can check its permissions with the app installed:

```sh
codesign -d --entitlements - /Applications/Glup.app
```

## Uninstall

Quit Glup and delete the app from Applications.
To delete what it saved too, remove `~/Library/Containers/com.luissantra.Glup`.

## Development

You need Xcode 26 or later in `/Applications/Xcode.app`; the Command Line Tools alone are not enough.

```sh
scripts/build-app.sh            # build/Glup.app
scripts/make-dmg.sh             # build/Glup.dmg, needs uv (brew install uv)

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
scripts/check-strings.sh        # every localized string has its Spanish translation
```

| Folder | Contents |
|---|---|
| `Sources/GlupCore` | The logic, with tests: the shape of the drop, the notch geometry, the pile, the screenshots folder and the shake gesture |
| `Sources/Glup` | The app: windows and dragging with AppKit, interface with SwiftUI |
| `Resources` | Icon, edited with Icon Composer, permissions and the Spanish strings |
| `docs` | The [website](https://luissantra.github.io/glup/), and the design and plans in [`docs/superpowers`](docs/superpowers) |

Quit Glup before opening it again: `open` does not restart a running app.

The app is signed ad hoc, so every build changes its identity.
After updating, macOS may no longer find files that were already in the pile, and may forget "Open at login".

Found a bug? [Report it here](https://github.com/Luissantra/glup/issues/new/choose).

## Credits

[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts), by Sindre Sorhus (MIT license).

## License

[GPL-3.0](LICENSE).

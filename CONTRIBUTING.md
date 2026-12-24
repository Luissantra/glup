# Contributing to Glup

Thanks for helping.
Bug reports, translations, ideas and code are all welcome, in English or Spanish.

## Report a bug

Use the [bug form](https://github.com/Luissantra/glup/issues/new/choose).
A screen recording helps more than anything else, because most of the app is movement.

## Propose a feature

Open an issue before writing code, so that you do not spend time on something that will not be merged.

Glup does one thing: you drop something in the notch and pick it up somewhere else.
A change has to serve that, and keep these promises:

- **No network access.** The sandbox does not ask for it, and it stays that way.
- **No copies of the user's files.** The app remembers where they are.
- **As few permissions and dependencies as possible.**

## Build and test

You need a Mac with Apple Silicon and Xcode 26 or later in `/Applications/Xcode.app`.
The Command Line Tools alone are not enough.

```sh
scripts/build-app.sh            # build/Glup.app

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
scripts/check-strings.sh        # every localized string has its Spanish translation
```

Quit Glup before opening a new build: `open` does not restart a running app.

The logic lives in `Sources/GlupCore` and has tests.
Windows, dragging and the interface live in `Sources/Glup`.

## Send a pull request

1. Fork the repository and create a branch from `main`.
2. Keep the change small and about one thing.
3. Add a small test for new logic in `GlupCore`.
4. Run the three checks above, which are the same ones CI runs.
5. Try it by hand with a real drag, and say in the pull request which display you used: with a notch, with Dynamic Island or without a notch.
6. If you change how something looks or moves, attach a screenshot or a recording.

The [manual checklist](docs/superpowers/e2e-checklist.md), written in Spanish, lists what automated tests cannot cover.

Any new text in the interface needs its Spanish translation in `Resources/es.lproj/Localizable.strings`.
If you do not speak Spanish, say so in the pull request and it will be added for you.

## Add a language

English is the source language, so each English string is its own key.

1. Copy `Resources/es.lproj` to `Resources/<code>.lproj`, for example `fr.lproj`.
2. Translate the text on the right side of each line, keeping placeholders such as `%lld` and `%@`.
3. Add the code to `CFBundleLocalizations` in `Resources/Info.plist`.
4. Copy the new folder in `scripts/build-app.sh`, next to `es.lproj`.
5. Build, set your Mac to that language and check that no text is cut off.

## License

Glup is licensed under [GPL-3.0](LICENSE), and contributions are accepted under the same license.

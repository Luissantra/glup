# English as the primary language - design

## Intent

Make Wormhole usable by people outside the Spanish-speaking world, keeping Spanish as a second language.

## Scope

- **App:** follows the Mac's language settings, with English as the development language and fallback, and Spanish as a translation.
  This covers menus, Settings, alerts, pile tiles and accessibility labels.
- **Website (`docs/index.html`):** the same page, written in English, switching to Spanish when the browser prefers Spanish.
  This covers visible text, demo file names and messages, accessibility labels and number formats.
  The title and share metadata are English only, because link previews do not run scripts.
- **Repository:** README, issue form, share image and any text in the demo GIF are English only.
  Code comments that are still in Spanish, including those in `docs/index.html`, are translated.

Not included: a language selector in the app or on the page, other languages, the historical plans and specs in `docs/superpowers`, and publishing a release.

## Approaches

- **English primary, Spanish kept (chosen):** every new user-facing string has to be written twice.
- **English only:** less to maintain, but Spanish speakers lose the app in their language.

## How

- **App:** English literals in the code are the keys, and `Resources/es.lproj/Localizable.strings` holds the Spanish.
  `scripts/build-app.sh` copies it into the bundle, `Info.plist` declares `en` and `es`, and strings built as `String` use `String(localized:)`.
  Counted strings keep the current singular and plural branches.
  No new dependency.
- **Website:** English in the HTML, one Spanish dictionary inside the same file, applied from `navigator.languages`.

## Verification

- One test that fails when a localized string in the code has no Spanish translation.
- Build the app and check menus and Settings in both languages, including clipped or truncated labels.
- Load the page in both languages, desktop and mobile widths.

## Note

The website describes the current app, so a new release should go out before the page is published.

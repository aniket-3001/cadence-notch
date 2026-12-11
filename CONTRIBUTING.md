# Contributing to Cadence

Thanks for wanting to help. Cadence is a small, spare-time project, so a few simple habits keep things easy for everyone.

## Before you start

- Search the [existing issues](https://github.com/aniket-3001/cadence-notch/issues) first.
- For anything bigger than a small fix, open an issue to talk it through before you write code.
- Cadence is a fork of [Boring Notch](https://github.com/TheBoredTeam/boring.notch). A bug in the notch window, shelf, calendar or other inherited parts may also belong there.

## Build and test

You need macOS 14 or later and Xcode 16 or later.

```bash
git clone https://github.com/aniket-3001/cadence-notch.git
cd cadence-notch
swift test                                   # unit tests, no app needed
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug \
  -derivedDataPath build CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" \
  ENABLE_HARDENED_RUNTIME=NO CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build
```

Do not build with `CODE_SIGNING_ALLOWED=NO` for an app you will run. It strips the sandbox entitlements. CI uses it only to check that the code compiles.

## Making a change

1. Fork the repository and create a branch from `main` (for example `fix/radio-search-crash`).
2. Keep each commit to one unit of work, with a message that says what changed and why.
3. Add or update tests for logic that doesn't need the app running. The tests live in `Tests/CadenceLogicTests`.
4. The helper protocol exists in two copies (`BoringNotchXPCHelper/` and `boringNotch/XPCHelperClient/`). Change both. A test checks they match.
5. Run `swift test` and build the app before you open a pull request.
6. Open a pull request against `main`. Describe the change, and add a screenshot or short recording for anything visual. Use `closes #123` to link the issue it fixes.

## What a good pull request looks like

- Small and focused. One idea per pull request.
- No unrelated formatting changes.
- Explains how you tested it, and on which macOS version.

## Licence

Cadence is GPL-3.0. By contributing, you agree that your contribution is released under the same licence. Do not copy in code you don't have the right to share, and keep the credits in the README and `THIRD_PARTY_LICENSES` accurate.

## Reporting security problems

Please don't open a public issue. Follow [SECURITY.md](SECURITY.md).

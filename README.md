# Squint

A value-study coach for people learning to draw. Pick a reference photo, draw it on paper with a pencil, take a photo of your drawing, and Squint shows where your values are too dark or too light, what's already working, and one thing to practise next.

**Live prototype:** https://somohanty04.github.io/squint/

Everything runs in the browser. Photos, history and settings stay on your device (localStorage). The optional Claude coach notes only work when the page is opened inside Claude; the measured feedback works anywhere.

## Repository layout

| Path | What it is |
| --- | --- |
| `index.html` | The web prototype, served by GitHub Pages |
| `ipad/` | The native iPad app (SwiftUI, iOS 17+) |

## Running the iPad app

You need a Mac with Xcode 15 or later.

1. Open `ipad/Squint.xcodeproj` in Xcode.
2. Pick an iPad simulator (or your own iPad, after choosing your team under Signing & Capabilities).
3. Press Run.

If you change the project settings, edit `ipad/project.yml` and regenerate the project with [XcodeGen](https://github.com/yonaskolb/XcodeGen): `cd ipad && xcodegen generate`.

The optional Claude coach notes need your own Anthropic API key. Enter it in the app's Settings; it is stored in the iPad's Keychain and only sent to Anthropic. No key is included in this repository.

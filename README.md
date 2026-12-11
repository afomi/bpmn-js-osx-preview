# BPMN Preview for macOS

See BPMN 2.0 diagrams on your Mac the way you see any other document.
Select a `.bpmn` file in Finder and press the space bar to preview it with Quick Look, or open it in the BPMN Preview app.

![A BPMN process diagram open in the BPMN Preview app, with zoom controls and the bpmn.io watermark](docs/screenshot.png)

Diagrams are drawn by [bpmn-js](https://bpmn.io/toolkit/bpmn-js/), entirely on your Mac.
Nothing is uploaded: the app and its Quick Look extension are sandboxed and read only the file you open.

Download the signed, notarized app from the [latest release](https://github.com/afomi/bpmn-js-osx-preview/releases/latest), or read more on the [project page](https://afomi.github.io/bpmn-js-osx-preview/).
To build it yourself, read on.

## Build and install

You need Xcode, Node.js 22 or later, and Google Chrome for the browser tests (see Test).
The app targets macOS 12 or later; so far it has been built and checked only on macOS 27.2 with Xcode 27.2 (and in CI on GitHub's macOS 15 runner).

```sh
npm ci
npm run build
cp -R "build/Build/Products/Debug/BPMN Preview.app" /Applications/
open "/Applications/BPMN Preview.app"
```

Opening the app once registers it with macOS, which enables the Quick Look preview.
BPMN Preview registers as an alternate viewer, so it doesn't take over `.bpmn` files from a BPMN editor you already use.
If no other app opens `.bpmn` files, double-clicking may open BPMN Preview; to choose it yourself, use Get Info › "Open with" › BPMN Preview › "Change All…".
Try it on `examples/hello.bpmn`.

## What it shows

- Read-only: you can pan and zoom, but not edit.
- The file must contain BPMN 2.0 diagram layout (BPMN DI). Process XML without layout can't be drawn, and you'll see a message saying so.
- UTF-8 files only.
- Files up to 20 MiB.

## If a file doesn't preview

- **Finder shows only an icon:** open BPMN Preview once from `/Applications`, then relaunch Finder (Option-right-click its Dock icon, then "Relaunch") and try again.
- **"There is no application set to open the document":** use Get Info › "Open with" › BPMN Preview › "Change All…".
- **"The diagram renderer stopped":** WebKit's renderer process ended. One known cause is a build without the outgoing-connections entitlement (`com.apple.security.network.client`) in `Configuration/*.entitlements`: a sandboxed WebKit view needs it to start its renderer, even for local files. Check Console.app for `WebContent` messages to find others.

## Test

```sh
npm test             # the viewer renders diagrams in headless Chrome, with no network requests
npm run test:native  # the Quick Look view controller renders them in WebKit and reports bad files
```

Both commands prepare the bpmn-js assets first, so they work straight after `npm ci`.
The browser tests drive Google Chrome at `/Applications/Google Chrome.app` through `playwright-core`, which doesn't download a browser.
To use another Chrome or Chromium, set `CHROME_PATH`:

```sh
CHROME_PATH="/Applications/Chromium.app/Contents/MacOS/Chromium" npm test
```

The native checks create the view controller directly, so they don't cover Finder, extension registration or the sandboxed Quick Look host.
[docs/FINDER-CHECK.md](docs/FINDER-CHECK.md) is the hands-on check for those.

CI runs both test commands and a full build on every push to `main` and every pull request that changes more than the docs or the landing page.

## Release

`scripts/release.sh` builds a universal Release, signs it with a Developer ID certificate, notarizes and staples it, and writes `dist/BPMN-Preview-<version>.zip`.
It needs a "Developer ID Application" certificate in your keychain and a notarytool profile, made once with `xcrun notarytool store-credentials bpmn-preview-notary --team-id <your team ID>`.
Set `TEAM_ID` if you aren't on team `J7BG69RNMA`, and `SKIP_NOTARIZE=1` to build and check the signature without notarizing; that writes `build/release/BPMN-Preview-<version>-unnotarized.zip` and leaves `dist/` alone.
The version in `package.json` is the only one: the project generator gives it to the app and its extension, and the script checks both.
Each stage checks its result, and the script prints the zip's SHA-256 only when every check has passed.
Run [docs/FINDER-CHECK.md](docs/FINDER-CHECK.md) before publishing a release.

## How it fits together

- `Resources/Viewer/`: the viewer page. `npm run assets` copies bpmn-js into `vendor/` (gitignored) from the pinned npm package.
- `Sources/App/`: the app that opens files.
- `Sources/Preview/`: the Quick Look extension.
- `Sources/Shared/`: the WebKit view both of them use.
- `scripts/generate-project.py`: the only source for the Xcode project and both Info.plist files. It rewrites them on every build and they are gitignored, so change bundle settings, file types and Quick Look settings there.
- `Configuration/*.entitlements`: the sandbox entitlements, written by hand.
- `Resources/Icon/`: the app icon, a BPMN exclusive gateway. Edit `AppIcon.svg`, then run `npm run icon` to rebuild the tracked `AppIcon.icns` (needs Chrome).

## License

MIT, see [LICENSE](LICENSE).
bpmn-js is © Camunda Services GmbH under its own license ([LICENSE.bpmn-js](LICENSE.bpmn-js)), which requires the bpmn.io watermark on rendered diagrams to stay visible and unchanged.

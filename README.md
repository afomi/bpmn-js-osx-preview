# BPMN Preview for macOS

See BPMN 2.0 diagrams on your Mac the way you see any other document.
Double-click a `.bpmn` file to open it, or select it in Finder and press the space bar to preview it with Quick Look.

Diagrams are drawn by [bpmn-js](https://bpmn.io/toolkit/bpmn-js/), entirely on your Mac.
Nothing is uploaded: the app and its Quick Look extension are sandboxed and read only the file you open.

## Build and install

You need macOS 12 or later, Xcode and Node.js 22 or later.

```sh
npm install
npm run build
cp -R "build/Build/Products/Debug/BPMN Preview.app" /Applications/
open "/Applications/BPMN Preview.app"
```

Opening the app once registers it with macOS.
After that, `.bpmn` files open in BPMN Preview, and the space bar previews them in Finder.
Try it on `Examples/hello.bpmn`.

## If a file doesn't preview

- **Finder shows only an icon:** relaunch Finder (Option-right-click its Dock icon, then "Relaunch"), then try again.
- **"There is no application set to open the document":** open BPMN Preview once from `/Applications`, or use Get Info › "Open with" › BPMN Preview › "Change All…".
- **"The diagram renderer stopped":** the build is missing the outgoing-connections entitlement (`com.apple.security.network.client`) in `Configuration/*.entitlements`. A sandboxed WebKit view needs it to start its renderer, even for local files.

## Test

```sh
npm test             # the viewer renders diagrams in headless Chromium, with no network requests
npm run test:native  # the Quick Look controller renders it in WebKit and reports bad files
```

## How it fits together

- `Resources/Viewer/`: the viewer page. `npm run assets` copies bpmn-js into `vendor/` (gitignored) from the pinned npm package.
- `Sources/App/`: the app that opens files.
- `Sources/Preview/`: the Quick Look extension.
- `Sources/Shared/`: the WebKit view both of them use.
- `scripts/generate-project.py`: writes the Xcode project, which is generated and gitignored.

## License

MIT, see [LICENSE](LICENSE).
bpmn-js is © Camunda Services GmbH under its own license ([LICENSE.bpmn-js](LICENSE.bpmn-js)), which requires the bpmn.io watermark on rendered diagrams to stay visible and unchanged.

# Finder check

The automated tests create the view controller directly.
They don't cover what a person actually does: install the app, double-click a file and press the space bar in Finder, with the extension running in its sandboxed Quick Look host.
Run this check by hand after a change to the Info.plist settings, the entitlements or the extension, and before any release.
Record each run under Results.

## Before you start

- A Mac you can install apps on. Note its macOS version (Apple menu › About This Mac) and the Xcode version.
- A fresh build: `npm ci && npm run build`.
- No earlier copy registered: quit BPMN Preview, delete any copy in `/Applications`, and remove old builds you have opened (another checkout's `build/` folder counts).
- For step 4, another app that opens `.bpmn` files, such as [Camunda Modeler](https://camunda.com/download/modeler/).
- Time: about 10 minutes.

## Steps

1. Install: `cp -R "build/Build/Products/Debug/BPMN Preview.app" /Applications/`, then open it from `/Applications` → an empty BPMN Preview window or an Open dialog appears.
2. Space bar: in Finder, select `Examples/hello.bpmn` and press the space bar → the Quick Look window draws the diagram, with the bpmn.io watermark in its lower right corner.
3. Double-click `Examples/hello.bpmn` → it opens in BPMN Preview, or in your current default app for `.bpmn` (see step 4). If macOS says there is no application set, write that down: it is a finding, not a failure of this step.
4. With another BPMN app installed:
   - Double-click a `.bpmn` file → the other app still opens it, because BPMN Preview registers only as an alternate viewer.
   - Press the space bar on the same file → BPMN Preview's Quick Look preview still appears.
   - Right-click › Open With → BPMN Preview is listed.
5. Bad files: press the space bar on each of these, made with a text editor → each shows a readable message, not a blank window:
   - a `.bpmn` file containing only `<definitions/>` (no BPMN DI)
   - a `.bpmn` file saved as UTF-16
6. Restart the Mac, then repeat step 2 → the preview still works.

## If something looks wrong

- An icon instead of a preview: relaunch Finder, then run `qlmanage -r` and try again. If it persists, run `pluginkit -mAvvv -i com.afomi.bpmn-js-osx-preview.quicklook` and note whether the line starts with `+` (enabled) and which path it lists.
- "The diagram renderer stopped": in Console.app, filter on `BPMN Preview` and copy the `WebContent` lines into the result.

## Done when

Steps 1–6 pass on the newest macOS you support, and the result is recorded below.

## Results

| Date | macOS | Xcode | Other BPMN app | Steps passed | Notes |
|---|---|---|---|---|---|
| 2026-12-09 | 27.2.1 | 27.2 | none | 2, 3 (partly) | Not a fresh install: run from `build/`, registered by hand with `lsregister`. Space bar and double-click worked after the network entitlement was added. Steps 1 and 4–6 not yet run. |

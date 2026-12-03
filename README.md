# React Native: full screen in the first frame, faster than Nitro UI

A prototype patch for React Native's iOS launch path. With the patch, the app shows its **full screen in the very first frame** (no blank frame), and it gets there **19% sooner than [Nitro UI](https://nitro-ui.com)**, measured on the same screen built with both frameworks.

![Nitro UI and React Native + patch, launched side by side](video/nitro-vs-rn.gif)

Videos: [`video/rn-vs-nitro-ui-launch.mp4`](video/rn-vs-nitro-ui-launch.mp4) (1080×1350, with the results) and [`video/nitro-vs-rn.mp4`](video/nitro-vs-rn.mp4).

## Results

iPhone 15 Pro Max, iOS 27.3. Time from process start to the first frame that the app commits. In all launches below, that first frame already had the full screen. 2 rounds × 10 warm launches per app, run one after the other.

| | Median | 25–75% | Min–max | Full screen in first frame |
|---|---|---|---|---|
| Nitro UI 0.3.0 | **97.2 ms** | 93.5–99.7 | 92.5–107.1 | 20/20 |
| **React Native + patch** | **78.7 ms** | 77.2–82.4 | 73.4–87.6 | 20/20 |

Raw data: [`results/final`](results/final).

For reference, React Native **without** the launch fixes in this patch, measured earlier on the same device and app (then still with the sample app's storyboard launch screen): the first frame is **blank** (at about 69 ms), and the content comes at about **121 ms** (Nitro UI: 109–113 ms in the same session). Raw data: [`results/rn-before-launch-fixes`](results/rn-before-launch-fixes).

**During the screen recording** (the video), the phone also streams its screen over USB, so both apps are slower: Nitro UI 113.7 ms, React Native + patch 96.1 ms (medians of 10 launches each, [`results/during-recording`](results/during-recording)). The video uses the median launch of each app.

### Are these production builds?

Yes, with two notes:

- Both apps are **Release** builds. Both run precompiled **Hermes bytecode** (both bundle files start with the Hermes bytecode header), with the release Hermes VM. React Native is built from source, at `facebook/react-native` commit `3f00329b50fd2e8d3fb6bc29fc87e2f38db6ac2a`.
- Both apps are signed with a development certificate (not App Store), and both contain the same small measurement probe (see [How it was measured](#how-it-was-measured)).

The two apps show the same screen: a food delivery home screen with categories, a promo card, 15 restaurant cards, and a tab bar ([`apps/rn/App.tsx`](apps/rn/App.tsx), [`apps/nitro-ui/ShopBench/src/App.tsx`](apps/nitro-ui/ShopBench/src/App.tsx)). Both use the same launch screen (an empty `UILaunchScreen`).

## What the patch does

### The problem

React Native uses two threads. The **main thread** owns the screen; only it can create views and commit a frame. The **JS thread** runs JavaScript: the bundle and React.

Today, nothing makes the first frame wait for the content:

```
main: [UIKit setup] [window shown → FIRST FRAME: BLANK] ..... [mount views → content]
JS:          [bundle ... waits for main ...] [React render] ─────┘
```

### The flow with the patch

```
main: [UIKit][RN host] [UIKit window setup ...........] [mount + text] → FIRST FRAME: FULL SCREEN
JS:                   [bundle][React render + layout]──────┘
```

1. In `didFinishLaunching`, the app creates the React Native host and starts the screen. The JS thread loads the bundle and renders while UIKit still sets up the window.
2. Right before the first frame, the main thread waits for the React render (if it is not done yet), then mounts the views.
3. Background threads draw the text at the same time as the mount.
4. The first frame has the full screen. After that, everything runs as before: later JavaScript runs on the JS thread.

### The changes, in simple words

The core patch is [`patches/react-native-first-frame.patch`](patches/react-native-first-frame.patch) (14 files, about 640 lines).

**1. Hold the first frame until the content is ready.**
*`RCTFabricSurface`, `SurfaceHandler`, `UIManager`, `RuntimeScheduler`*
Two new ways to start a screen:
- `startSynchronously`: the main thread borrows the JS engine, runs React itself, mounts the views, and gives the engine back.
- `mountFirstRenderSynchronously`: the JS thread runs React as usual. Right before the first frame, the main thread waits for that work and mounts it.

While the main thread waits, it still runs the small jobs that the JS thread asks of it. Without that, both threads wait for each other. This is why the existing `synchronouslyWaitFor:` always times out at launch.

**2. Do not create a `UISwitch` at every launch.** *`RCTInstance.mm`*
At startup, React Native created a `UISwitch` on the main thread only to read its size, even in apps without a Switch. The patch removes this call. The Switch component reads the size when it first needs it. In the default start path, this saved about 20 ms.

**3. Do not make the JS thread wait for the main thread.** *`RCTInstance.mm`*
While the bundle loads, JavaScript reads two native modules, `PlatformConstants` and `DeviceInfo`. Both must be created on the main thread. The JS thread stopped and waited (about 13 ms) until UIKit had finished with the main thread. The patch creates both modules on the main thread before the bundle runs. The bundle now loads about 1 ms after the host starts.

**4. Never run the app before the bundle has loaded.** *`UIManager`, `RCTInstance.mm`*
Starting a screen calls `runApplication` in JavaScript, which exists only after the bundle has run. A screen started early could call it too soon, and the app crashed ("AppRegistryBinding::startSurface failed. Global was not installed."). Screens now start through a queue that holds the call until the bundle has run.

**5. Draw text on several cores.** *`RCTParagraphComponentView`, `RCTMountingManager`*
Before, each Text view drew its glyphs one after another, on the main thread, during the first frame. Now background threads draw the text into images while the main thread creates the views. The main thread then draws what is left, and each view only shows its ready image. The background threads run at a lower priority, so they do not take the main thread's fast core.

**6. Start earlier.** *the app, not the patch*
The app starts React Native in `didFinishLaunching`, before the window exists ([`patches/helloworld-benchmark-app.patch`](patches/helloworld-benchmark-app.patch)). Today this needs Objective-C runtime calls; a real version needs a clean API on `RCTReactNativeFactory`.

## Limits and risks

- **Prototype.** iOS only, no feature flag, and no tests were run (Jest, Fantom, or native).
- **No timeout.** If the JS render never finishes, the main thread waits forever. A real version needs a timeout and a fallback to today's start.
- **Dev mode.** In Debug, the bundle comes over the network. The wait must be off in dev, or short.
- **Text drawing off the main thread.** Dynamic colors (for example dark mode) are probably resolved without the view's trait collection. Not tested.
- **Thread coordination.** Parts 1 and 5 add coordination between threads; while building them I hit a deadlock, a crash, and two races. Parts 2, 3, and 4 *remove* coordination and are the safe first steps upstream.
- **Evidence.** One app, one device, warm launches only.

## How it was measured

- **Probe** ([`bench/probe/BenchProbe.swift`](bench/probe/BenchProbe.swift), the same code in both apps, installed in the app delegate's `init`): after each Core Animation commit, it counts the visible views in the app's windows and records the time since process start. "First frame" is the first commit with visible views. "Full screen in first frame" means that commit already had at least 90% of the final views. After 4 s it writes one JSON line to `Documents/bench.jsonl`.
- **Launches**: `xcrun devicectl device process launch`, 11 per round, the first one dropped ([`bench/devbench.sh`](bench/devbench.sh), summary with [`bench/analyze.py`](bench/analyze.py)).
- **Video**: the iPhone screen is recorded over USB (the same source QuickTime uses) with `screenrec.swift` from [magrinj/rn-vs-exact-chat](https://github.com/magrinj/rn-vs-exact-chat) ([`video/record.sh`](video/record.sh)). The clips are aligned on the first frame of iOS's launch animation and composed with [`video/compose.py`](video/compose.py) and [`video/compose_tweet.py`](video/compose_tweet.py). The recording runs at up to 60 frames/s, so times read from the video are good to about ±17 ms.

## Repo layout

| Path | Contents |
|---|---|
| `patches/react-native-first-frame.patch` | The React Native patch (against `3f00329b50f`) |
| `patches/helloworld-benchmark-app.patch` | The benchmark app, as changes to `private/helloworld` in the React Native repo |
| `apps/rn` | The React Native benchmark app files (`App.tsx`, `data.ts`, app and scene delegates) |
| `apps/nitro-ui/ShopBench` | The Nitro UI benchmark app (Nitro UI 0.3.0) |
| `bench` | Probe, launch scripts, analysis |
| `results` | Raw probe data (one JSON line per launch) |
| `video` | Videos and the scripts that made them |

## Reproduce

React Native (from a React Native checkout at `3f00329b50f`):

```sh
git apply patches/react-native-first-frame.patch patches/helloworld-benchmark-app.patch
cp apps/rn/data.ts private/helloworld/
yarn install && yarn --cwd packages/react-native-codegen build
(cd packages/react-native && node -e "require('./scripts/codegen/generate-artifacts-executor/generateFBReactNativeSpecIOS').generateFBReactNativeSpecIOS('.')")
cd private/helloworld/ios && pod install
xcodebuild -workspace HelloWorld.xcworkspace -scheme HelloWorld -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' DEVELOPMENT_TEAM=<team> PRODUCT_BUNDLE_IDENTIFIER=dev.launchbench.rn \
  -allowProvisioningUpdates build
```

Nitro UI:

```sh
cd apps/nitro-ui/ShopBench && bun install
xcodebuild -project ios/NitroUI.xcodeproj -scheme NitroUI -configuration Release -destination 'generic/platform=iOS' \
  DEVELOPMENT_TEAM=<team> PRODUCT_BUNDLE_IDENTIFIER=dev.launchbench.nitro -allowProvisioningUpdates build
```

Measure (install both apps first):

```sh
DEV=<iPhone UDID> bench/devbench.sh nitro dev.launchbench.nitro 11
DEV=<iPhone UDID> bench/devbench.sh rn-early dev.launchbench.rn 11 BENCH_RN_MODE=early
```

`BENCH_RN_MODE` selects how React Native starts: `async` (today's flow), `main` (`startSynchronously`), `overlap`, `early` (used for the results), `earliest`, or `wait` (`synchronouslyWaitFor:`, which times out). `BENCH_PARALLEL_TEXT=0` turns off part 5.

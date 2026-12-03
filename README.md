# React Native: full screen in the first frame

A prototype patch for React Native's iOS launch path. With the patch, the app shows its **full screen in its first frame** (no blank frame). The same screen is built with React Native + patch, [Nitro UI](https://nitro-ui.com), [Exact](https://github.com/expo/exact) and plain UIKit, and the launch of each one is measured on the same iPhone.

![The first frame of each app. Nitro UI's first frame is blank; its content comes in frame 2.](results/final4/images/first-commits.png)

## Results

iPhone 15 Pro Max, iOS 27.3. Time from process start to the end of the first frame commit that holds the full screen. Cold launches without Instruments, 10 counted launches per app (React Native: 40), all in one session, thermal state nominal for every launch.

| | Full screen (median) | 25–75% | Min–max | First frame | React Native + patch compared with this app, same launches paired |
|---|---|---|---|---|---|
| UIKit (Auto Layout) | **61.7 ms** | 60.9–63.4 | 59.0–66.4 | full screen | RN slower by **15.0 ms** (95% CI 11.9 to 16.5), 10 of 10 pairs |
| Exact | **62.4 ms** | 61.6–63.5 | 61.1–64.9 | full screen | RN slower by **13.8 ms** (95% CI 12.0 to 17.8), 10 of 10 pairs |
| UIKit (frames, no Auto Layout) | **65.8 ms** | 64.6–67.0 | 64.2–70.4 | full screen | RN slower by **10.3 ms** (95% CI 7.5 to 12.2), 10 of 10 pairs |
| **React Native + patch** | **77.4 ms** | 76.1–79.6 | 72.5–86.8 | full screen | — |
| Nitro UI 0.3.0 | **109.7 ms** | 104.5–111.7 | 102.6–115.4 | **blank** (52.4 ms) | RN faster by **26.3 ms** (95% CI 22.1 to 29.4), 10 of 10 pairs |

In short: React Native + patch shows the full screen about 10–15 ms after native UIKit and Exact, and about 26 ms before Nitro UI. Nitro UI has the earliest first frame, but that frame is a blank splash.

Raw data: [`results/final4`](results/final4) (one JSON line per launch). Summary: `python3 bench/analyze.py results/final4`.

**Absolute times change from session to session by about 5–15 ms.** In an earlier run with only React Native + patch and Nitro UI, the medians were 72.6 ms and 92.4 ms (React Native faster by 20.7 ms, 10 of 10 pairs). Compare apps with the paired difference from the same session, not with absolute times from different sessions.

### Builds

- All apps are **Release** builds, signed with a development certificate (not App Store). All contain the same measurement probe.
- React Native is built from source at `facebook/react-native` commit `3f00329b50fd2e8d3fb6bc29fc87e2f38db6ac2a`, with precompiled Hermes bytecode. Nitro UI 0.3.0, also with Hermes bytecode. Exact at `expo/exact` commit `d0d29efa9a508b19f42ca357b1d099526fef68b3` (release, production trust). UIKit: Swift, no third-party code.
- The screen: a food delivery home screen with a header, search bar, categories, a promo card, 15 restaurant cards and a tab bar. Fixed sizes and colors, so that every version draws the same pixels. All apps use an empty `UILaunchScreen`.

## How it was measured

### What is measured

**Time to full screen**: from the start of the process to the end of the first Core Animation commit that holds the full screen. This is the frame that the user sees first with real content. The pixels reach the display one refresh after the commit; that delay is the same for all apps.

### The probe

[`bench/probe/BenchProbe.swift`](bench/probe/BenchProbe.swift) is the same code in all five apps. It is installed before `UIApplicationMain` or in the app delegate's `init`, before any frame. It does no work during launch except to record:

- **Process start**: the kernel's start time of the process (`sysctl` `KERN_PROC_PID`), on the same clock as the probe (the monotonic clock is anchored once to the wall clock).
- **The app's first commit**: UIKit commits the first frame inside the block that `-[UIApplication _firstCommitBlock]` returns. The probe wraps that block and records the time right after it.
- **Each later commit**: a passive `UIUpdateLink` (iOS 18+) with the `.afterCATransactionCommit` action records each commit in UIKit's update sequence, for 1 s after the first commit.
- **What each commit holds**: the number of visible views in the app's windows, right after the commit.

After 4 s it writes one JSON line to `Documents/bench.jsonl`.

**Full screen** = the first commit with at least 90% of the final view count. Exact draws its screen into few `UIView`s (9), so for Exact the image check below decides.

### Checks of the probe

- **Image check** ([`bench/imgcheck.py`](bench/imgcheck.py)): one extra launch per app with `BENCH_SNAPSHOT=1` saves an image of the windows after each recorded commit and at the end. These launches are not counted. Result: for React Native + patch, Exact and both UIKit versions, 0.0% of pixels differ between the first commit and the final screen. For Nitro UI, 50.4% differ in the first commit (blank) and 0.0% in the second.
- **Instruments**: the "Animation Hitches" template gives Apple's launch phases ("Initial Frame Rendering") and the app's update intervals. The probe's clock is aligned to the trace at the first commit (the end of "Initial Frame Rendering"). After that, each `UIUpdateLink` time comes 2–3 ms after the end of the matching update in the trace. The trace parser is [`bench/trace/parse.py`](bench/trace/parse.py).

### Why the table does not use Instruments times

Instruments slows the launch down, by a different amount for each app. For example, Exact takes 62 ms without Instruments and about 200 ms with it. With Instruments, React Native + patch spends about 12 ms more than Nitro UI before `main`, but without Instruments the time from process start to the probe load (at `main`) is the same for both (about 22 ms). So the traces confirm what each commit holds, but they cannot rank the apps. The table uses launches without Instruments, which is how users launch apps.

Note for Instruments on a device: if a trace is stopped before it ends, the app stays suspended on the phone and old `DTServiceHub` processes stay on the Mac. After that, every launch hangs, for every app. [`bench/run-final.sh`](bench/run-final.sh) stops both after each trace.

### Launches

[`bench/run-final.sh`](bench/run-final.sh) runs everything:

- A free Apple team allows only 3 apps on a device. So React Native stays installed, and Exact, UIKit and Nitro UI take turns in one app slot (bundle ID `dev.launchbench.nitro`), one block each.
- In each block: 2 warm-up launches of each app, then 11 launches of the block's app and 11 of React Native, one after the other. The first counted launch of each app is dropped. Each launch is a cold start: the process was stopped before.
- Launches use `xcrun devicectl device process launch`. The app runs for 5 s, then it is stopped.
- Then one image-check launch and 4 Instruments traces per block.
- The paired difference compares each launch of an app with the React Native launch right after it, in the same block. The confidence interval is a bootstrap of the median of the pairs.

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
main: [UIKit][RN host] [UIKit window setup ...........] [wait][mount + text] → FIRST FRAME: FULL SCREEN
JS:                   [bundle][React render + layout]──────┘
```

1. In `didFinishLaunching`, the app creates the React Native host and starts the screen. The JS thread loads the bundle and renders while UIKit still sets up the window.
2. At the end of the scene delegate, right before the first frame, the main thread waits for the React render (if it is not done yet), then mounts the views (`mountFirstRenderSynchronously`, the `earlywait` mode).
3. Background threads draw the text at the same time as the mount.
4. The first frame has the full screen. After that, everything runs as before: later JavaScript runs on the JS thread.

### The changes, in simple words

The core patch is [`patches/react-native-first-frame.patch`](patches/react-native-first-frame.patch) (14 files, about 640 lines).

**1. Hold the first frame until the content is ready.**
*`RCTFabricSurface`, `SurfaceHandler`, `UIManager`, `RuntimeScheduler`*
Two new ways to start a screen:
- `startSynchronously`: the main thread borrows the JS engine, runs React itself, mounts the views, and gives the engine back.
- `mountFirstRenderSynchronously`: the JS thread runs React as usual. Right before the first frame, the main thread waits for that work and mounts it. The results use this one.

While the main thread waits, it still runs the small jobs that the JS thread asks of it. Without that, both threads wait for each other. This is why the existing `synchronouslyWaitFor:` always times out at launch.

**2. Do not create a `UISwitch` at every launch.** *`RCTInstance.mm`*
At startup, React Native created a `UISwitch` on the main thread only to read its size, even in apps without a Switch. The patch removes this call. The Switch component reads the size when it first needs it.

**3. Do not make the JS thread wait for the main thread.** *`RCTInstance.mm`*
While the bundle loads, JavaScript reads two native modules, `PlatformConstants` and `DeviceInfo`. Both must be created on the main thread. The JS thread stopped and waited until UIKit had finished with the main thread. The patch creates both modules on the main thread before the bundle runs.

**4. Never run the app before the bundle has loaded.** *`UIManager`, `RCTInstance.mm`*
Starting a screen calls `runApplication` in JavaScript, which exists only after the bundle has run. A screen started early could call it too soon, and the app crashed ("AppRegistryBinding::startSurface failed. Global was not installed."). Screens now start through a queue that holds the call until the bundle has run.

**5. Draw text on several cores.** *`RCTParagraphComponentView`, `RCTMountingManager`*
Before, each Text view drew its glyphs one after another, on the main thread, during the first frame. Now background threads draw the text into images while the main thread creates the views. The main thread then draws what is left, and each view only shows its ready image. The background threads run at a lower priority, so they do not take the main thread's fast core.

**6. Start earlier.** *the app, not the patch*
The app starts React Native in `didFinishLaunching`, before the window exists, and calls `mountFirstRenderSynchronously` at the end of the scene delegate ([`patches/helloworld-benchmark-app.patch`](patches/helloworld-benchmark-app.patch)). Today this needs Objective-C runtime calls; a real version needs a clean API on `RCTReactNativeFactory`.

## Limits and risks

- **Prototype.** iOS only, no feature flag, and no tests were run (Jest, Fantom, or native).
- **No timeout.** If the JS render never finishes, the main thread waits forever. A real version needs a timeout and a fallback to today's start.
- **Dev mode.** In Debug, the bundle comes over the network. The wait must be off in dev, or short.
- **Text drawing off the main thread.** Dynamic colors (for example dark mode) are probably resolved without the view's trait collection. Not tested.
- **Thread coordination.** Parts 1 and 5 add coordination between threads; while building them I hit a deadlock, a crash, and two races. Parts 2, 3, and 4 *remove* coordination and are the safe first steps upstream.
- **Evidence.** One screen, one device, one OS version.

## Earlier results in this repo (superseded)

The first version of this repo (commit `9619eaa`) reported React Native + patch at 78.7 ms and Nitro UI at 97.2 ms, with the `early` mode. Those numbers are replaced by the table above, for two reasons:

- The earlier probe ([`bench/earlier/BenchProbe-v1.swift`](bench/earlier/BenchProbe-v1.swift)) counted views from a run loop observer. It could see views before the commit that showed them, and it saw Nitro UI's content about 20 ms early.
- The `early` mode does not make the first frame wait for React, so the first frame can be blank. The `earlywait` mode fixes this, and the results use it.

The earlier data and scripts are in [`results/earlier-*`](results) and [`bench/earlier`](bench/earlier). The videos in [`video`](video) were recorded with the `early` mode and the earlier method. Also, iOS shows a launch snapshot during a screen recording, so a video cannot show the time of the first frame exactly.

## Repo layout

| Path | Contents |
|---|---|
| `patches/react-native-first-frame.patch` | The React Native patch (against `3f00329b50f`) |
| `patches/helloworld-benchmark-app.patch` | The React Native benchmark app, as changes to `private/helloworld` in the React Native repo |
| `patches/exact-host-probe.patch` | The probe in Exact's iOS host (against `expo/exact` `d0d29efa`) |
| `apps/rn` | The React Native benchmark app files (`App.tsx`, `data.ts`, app and scene delegates) |
| `apps/nitro-ui/ShopBench` | The Nitro UI app (Nitro UI 0.3.0) |
| `apps/exact/shopbench` | The Exact app (`app.contract`, `app.ts`) |
| `apps/uikit/UIKitBench` | The UIKit app (XcodeGen `project.yml`; Auto Layout, or frames with `BENCH_UIKIT_LAYOUT=frames`) |
| `bench` | Probe, run script, analysis, image check, trace parser; `bench/earlier`: the first version |
| `results/final4` | Raw probe data of the final run, image-check results and the first-frame image |
| `video` | Videos from the first version, and the scripts that made them |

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

UIKit:

```sh
cd apps/uikit/UIKitBench && xcodegen generate
xcodebuild -project UIKitBench.xcodeproj -scheme UIKitBench -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' DEVELOPMENT_TEAM=<team> PRODUCT_BUNDLE_IDENTIFIER=dev.launchbench.nitro \
  -allowProvisioningUpdates build
```

Exact (an `expo/exact` checkout at `d0d29efa` next to the app folder, named `exact`, with `patches/exact-host-probe.patch` applied):

```sh
cd apps/exact/shopbench
DEVELOPMENT_TEAM=<team> bun exact.mjs ios --release --device --phone <iPhone UDID> --json
```

Measure (install React Native first):

```sh
DEV=<iPhone UDID> EXACT_APP=<.../ShopBench.app> UIKIT_APP=<.../UIKitBench.app> NITRO_APP=<.../NitroUI.app> \
  bench/run-final.sh out
python3 bench/imgcheck.py out && python3 bench/analyze.py out
```

`BENCH_RN_MODE` selects how React Native starts: `async` (today's flow), `main` (`startSynchronously`), `early`, `earlywait` (used for the results), `overlap`, `earliest`, `earlymain`, or `wait` (`synchronouslyWaitFor:`, which times out). `BENCH_PARALLEL_TEXT=0` turns off part 5.

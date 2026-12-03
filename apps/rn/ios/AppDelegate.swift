/*
 * Copyright (c) Meta Platforms, Inc. and affiliates.
 *
 * This source code is licensed under the MIT license found in the
 * LICENSE file in the root directory of this source tree.
 */

import React
import ReactAppDependencyProvider
import React_RCTAppDelegate
import UIKit

/// Launch benchmark: milliseconds since the process started.
func benchMsSinceStart() -> Double {
  var info = kinfo_proc()
  var size = MemoryLayout<kinfo_proc>.stride
  var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
  sysctl(&mib, 4, &info, &size, nil, 0)
  let start = Double(info.kp_proc.p_starttime.tv_sec) * 1000 + Double(info.kp_proc.p_starttime.tv_usec) / 1000
  var now = timeval()
  gettimeofday(&now, nil)
  return Double(now.tv_sec) * 1000 + Double(now.tv_usec) / 1000 - start
}

let benchEnv = ProcessInfo.processInfo.environment

/// The factory delegate, shared so that the app delegate can start React Native before the scene connects.
class BenchFactoryDelegate: RCTDefaultReactNativeFactoryDelegate {
  override func bundleURL() -> URL? {
    #if DEBUG
    RCTBundleURLProvider.sharedSettings().jsBundleURL(forBundleRoot: "index")
    #else
    Bundle.main.url(forResource: "main", withExtension: "jsbundle")
    #endif
  }
}

enum Bench {
  static var factoryDelegate: BenchFactoryDelegate?
  static var factory: RCTReactNativeFactory?
  /// "early" mode: the root view, created and started in didFinishLaunching.
  static var earlyRootView: UIView?

  /// Creates the root view (and the React Native host), and optionally starts the surface:
  /// the JavaScript thread then loads the bundle and renders while UIKit connects the scene.
  static func startEarly(startSurface: Bool) {
    let factory = makeFactory()
    let rootView = factory.rootViewFactory.view(withModuleName: "HelloWorld", initialProperties: nil)
    earlyRootView = rootView
    if startSurface {
      surface(of: rootView)?.perform(NSSelectorFromString("start"))
    }
    BenchProbe.mark("rnEarlyStarted")
  }

  static func surface(of rootView: UIView?) -> NSObject? {
    (rootView as? RCTSurfaceHostingView)?.surface as? NSObject
  }

  /// Runs `block` once, on the main run loop, right before Core Animation commits the next frame.
  static func beforeNextCommit(_ block: @escaping () -> Void) {
    var observer: CFRunLoopObserver?
    // Order 1_999_000: before Core Animation's commit observer (2_000_000).
    observer = CFRunLoopObserverCreateWithHandler(
      kCFAllocatorDefault, CFRunLoopActivity.beforeWaiting.rawValue, false, 1_999_000
    ) { _, _ in
      block()
      if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
  }

  static func makeFactory() -> RCTReactNativeFactory {
    if let factory { return factory }
    let delegate = BenchFactoryDelegate()
    delegate.dependencyProvider = RCTAppDependencyProvider()
    let factory = RCTReactNativeFactory(delegate: delegate)
    factoryDelegate = delegate
    Bench.factory = factory
    return factory
  }
}

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
  override init() {
    BenchProbe.install()
    super.init()
    if benchEnv["BENCH_RN_MODE"] == "earliest" {
      // Before UIKit's launch work: the JavaScript thread starts as soon as possible.
      Bench.startEarly(startSurface: true)
    }
  }

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    if benchEnv["BENCH_RN_MODE"] == "early" || benchEnv["BENCH_RN_MODE"] == "earlymain" {
      // "earlymain" renders on the main thread later (startSynchronously); "early" starts now.
      Bench.startEarly(startSurface: benchEnv["BENCH_RN_MODE"] == "early")
    }
    if benchEnv["BENCH_PREWARM"] == "1" {
      // Start the React Native host now: the JavaScript thread loads the bundle
      // while UIKit connects the scene.
      let factory = Bench.makeFactory()
      // devMenuConfiguration is nil in Release, which the Swift signature does not allow,
      // so call the method like startReactNative does, through the Objective-C runtime.
      let selector = NSSelectorFromString("initializeReactHostWithLaunchOptions:bundleConfiguration:devMenuConfiguration:")
      typealias Initialize = @convention(c) (AnyObject, Selector, AnyObject?, AnyObject?, AnyObject?) -> Void
      let initialize = unsafeBitCast(factory.rootViewFactory.method(for: selector), to: Initialize.self)
      initialize(factory.rootViewFactory, selector, nil, factory.bundleConfiguration, factory.devMenuConfiguration)
      NSLog("BENCH prewarm done at %.1f ms", benchMsSinceStart())
    }
    return true
  }
}

// MARK: - Launch benchmark probe (identical copy in both apps)
// After each Core Animation commit on the main run loop, it counts the views in the app's windows
// and logs every change with its time since process start. After 4 s it appends one JSON line
// to Documents/bench.jsonl. Install it from the app delegate's init, before any frame.
enum BenchProbe {
  private static var startMs = 0.0
  private static var events: [[Double]] = []
  private static var marks: [String: Double] = [:]
  private static var lastCount = -1
  private static var observer: CFRunLoopObserver?

  private static func wallMs() -> Double {
    var now = timeval()
    gettimeofday(&now, nil)
    return Double(now.tv_sec) * 1000 + Double(now.tv_usec) / 1000
  }

  private static func sinceStart() -> Double { wallMs() - startMs }

  private static func countViews(_ view: UIView) -> Int {
    var n = 1
    for sub in view.subviews where !sub.isHidden && sub.alpha > 0.01 {
      n += countViews(sub)
    }
    return n
  }

  private static func countAllWindows() -> Int {
    var n = 0
    for scene in UIApplication.shared.connectedScenes {
      guard let windowScene = scene as? UIWindowScene else { continue }
      for window in windowScene.windows where !window.isHidden {
        n += countViews(window)
      }
    }
    return n
  }

  private static let lock = NSLock()

  /// Records the first time `name` happens. Thread-safe.
  static func mark(_ name: String) {
    let t = sinceStart()
    lock.lock()
    if marks[name] == nil { marks[name] = t }
    lock.unlock()
  }

  static func install() {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    sysctl(&mib, 4, &info, &size, nil, 0)
    startMs = Double(info.kp_proc.p_starttime.tv_sec) * 1000 + Double(info.kp_proc.p_starttime.tv_usec) / 1000
    mark("probeLoaded")

    // Order 2000500: after Core Animation's commit observer (2000000), so we see what was just committed.
    let activities = CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue
    observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, activities, true, 2_000_500) { _, _ in
      let n = countAllWindows()
      if n != lastCount {
        lastCount = n
        events.append([(sinceStart() * 100).rounded() / 100, Double(n)])
      }
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)

    let center = NotificationCenter.default
    center.addObserver(forName: UIApplication.didFinishLaunchingNotification, object: nil, queue: nil) { _ in
      mark("didFinishLaunching")
    }
    center.addObserver(forName: UIScene.willConnectNotification, object: nil, queue: nil) { _ in
      mark("sceneWillConnect")
    }
    center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in
      mark("didBecomeActive")
    }
    // React Native only: posted on the JavaScript thread right after the bundle has run.
    center.addObserver(forName: Notification.Name("RCTInstanceDidLoadBundle"), object: nil, queue: nil) { _ in
      mark("rnBundleLoaded")
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { flush() }
  }

  /// Sorted distinct `contentsScale` values of React Native text layers (checks that text is not drawn at 1x).
  private static func textScales() -> [Double] {
    var scales = Set<Double>()
    func visit(_ view: UIView) {
      if NSStringFromClass(type(of: view)).contains("ParagraphTextView"), view.layer.contents != nil {
        scales.insert(Double(view.layer.contentsScale))
      }
      view.subviews.forEach(visit)
    }
    for scene in UIApplication.shared.connectedScenes {
      (scene as? UIWindowScene)?.windows.forEach(visit)
    }
    return scales.sorted()
  }

  private static func flush() {
    if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
    observer = nil
    let line: [String: Any] = [
      "label": ProcessInfo.processInfo.environment["BENCH_LABEL"] ?? "",
      "final": countAllWindows(),
      "textScales": textScales(),
      "marks": { lock.lock(); defer { lock.unlock() }; return marks }(),
      "events": events,
    ]
    guard let json = try? JSONSerialization.data(withJSONObject: line),
      let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    else { return }
    let url = dir.appendingPathComponent("bench.jsonl")
    if !FileManager.default.fileExists(atPath: url.path) {
      FileManager.default.createFile(atPath: url.path, contents: nil)
    }
    if let handle = try? FileHandle(forWritingTo: url) {
      handle.seekToEndOfFile()
      handle.write(json)
      handle.write(Data("\n".utf8))
      try? handle.close()
    }
  }
}

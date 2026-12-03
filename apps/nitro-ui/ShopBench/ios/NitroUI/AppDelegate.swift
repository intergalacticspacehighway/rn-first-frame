import NitroUIApp
import NitroUIDev
import NitroUIRuntime
import UIKit

@main
final class AppDelegate: NitroUIAppDelegate {
  override init() {
    BenchProbe.install()
    super.init()
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    nitroUIRegisterAppModules()
    registerDevLoader()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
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

  private static func flush() {
    if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
    observer = nil
    let line: [String: Any] = [
      "label": ProcessInfo.processInfo.environment["BENCH_LABEL"] ?? "",
      "final": countAllWindows(),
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

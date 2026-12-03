// Launch probe, injected with DYLD_INSERT_LIBRARIES into any iOS Simulator app.
// After each Core Animation commit on the main run loop, it counts the views in the app's windows.
// Every change in that count is logged with its time since process start.
// After 4 s it appends one JSON line to $BENCH_OUT.
#import <UIKit/UIKit.h>
#import <sys/sysctl.h>
#import <sys/time.h>

static double gStartUs;            // process start, wall clock, microseconds
static NSMutableArray *gEvents;    // [ms, viewCount]
static NSMutableDictionary *gMarks; // name -> ms
static NSInteger gLastCount = -1;
static CFRunLoopObserverRef gObserver;

static double nowUs(void) {
  struct timeval tv;
  gettimeofday(&tv, NULL);
  return tv.tv_sec * 1e6 + tv.tv_usec;
}

static double sinceStartMs(void) { return (nowUs() - gStartUs) / 1000.0; }

static NSInteger countViews(UIView *v) {
  NSInteger n = 1;
  for (UIView *sub in v.subviews) {
    if (!sub.hidden && sub.alpha > 0.01) n += countViews(sub);
  }
  return n;
}

static NSInteger countAllWindows(void) {
  UIApplication *app = [UIApplication sharedApplication];
  if (app == nil) return -1;
  NSInteger n = 0;
  for (UIScene *scene in app.connectedScenes) {
    if (![scene isKindOfClass:[UIWindowScene class]]) continue;
    for (UIWindow *w in ((UIWindowScene *)scene).windows) {
      if (w.hidden) continue;
      n += countViews(w);
    }
  }
  return n;
}

static void mark(NSString *name) {
  if (gMarks[name] == nil) gMarks[name] = @(sinceStartMs());
}

static void flush(void) {
  if (gObserver) {
    CFRunLoopRemoveObserver(CFRunLoopGetMain(), gObserver, kCFRunLoopCommonModes);
    gObserver = NULL;
  }
  const char *out = getenv("BENCH_OUT");
  if (out == NULL) return;
  const char *label = getenv("BENCH_LABEL");
  NSDictionary *line = @{
    @"label" : label ? @(label) : @"",
    @"final" : @(countAllWindows()),
    @"marks" : gMarks,
    @"events" : gEvents,
  };
  NSData *json = [NSJSONSerialization dataWithJSONObject:line options:0 error:nil];
  NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:@(out)];
  if (fh == nil) {
    [[NSFileManager defaultManager] createFileAtPath:@(out) contents:nil attributes:nil];
    fh = [NSFileHandle fileHandleForWritingAtPath:@(out)];
  }
  [fh seekToEndOfFile];
  [fh writeData:json];
  [fh writeData:[@"\n" dataUsingEncoding:NSUTF8StringEncoding]];
  [fh closeFile];
}

__attribute__((constructor)) static void BenchProbeInit(void) {
  int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
  struct kinfo_proc info;
  size_t size = sizeof(info);
  sysctl(mib, 4, &info, &size, NULL, 0);
  gStartUs = info.kp_proc.p_starttime.tv_sec * 1e6 + info.kp_proc.p_starttime.tv_usec;

  gEvents = [NSMutableArray new];
  gMarks = [NSMutableDictionary new];
  mark(@"probeLoaded");

  // Order 2000500: after Core Animation's commit observer (2000000), so we see what was just committed.
  gObserver = CFRunLoopObserverCreateWithHandler(
      kCFAllocatorDefault, kCFRunLoopBeforeWaiting | kCFRunLoopExit, true, 2000500,
      ^(CFRunLoopObserverRef observer, CFRunLoopActivity activity) {
        NSInteger n = countAllWindows();
        if (n != gLastCount) {
          gLastCount = n;
          [gEvents addObject:@[ @(round(sinceStartMs() * 100) / 100), @(n) ]];
        }
      });
  CFRunLoopAddObserver(CFRunLoopGetMain(), gObserver, kCFRunLoopCommonModes);

  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  [nc addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil
              usingBlock:^(NSNotification *n) { mark(@"didFinishLaunching"); }];
  [nc addObserverForName:UISceneWillConnectNotification object:nil queue:nil
              usingBlock:^(NSNotification *n) { mark(@"sceneWillConnect"); }];
  [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil
              usingBlock:^(NSNotification *n) { mark(@"didBecomeActive"); }];

  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ flush(); });
}

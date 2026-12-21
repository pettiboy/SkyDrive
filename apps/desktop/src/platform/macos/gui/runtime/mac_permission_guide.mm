#include "mac_permission_guide.h"

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

namespace {
using crossdesk::MacPermissionPane;
constexpr CGFloat kWidth = 468, kHeight = 116;
constexpr NSTimeInterval kOpenTimeout = 45, kGuideTimeout = 180;

// Window geometry alone is available before either permission is granted.
// Never read the contents, title or accessibility tree of System Settings.
NSRect SettingsFrame(pid_t pid) {
  NSArray* windows = CFBridgingRelease(CGWindowListCopyWindowInfo(
      kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
  for (NSDictionary* info in windows) {
    if ([info[(__bridge NSString*)kCGWindowOwnerPID] intValue] != pid ||
        [info[(__bridge NSString*)kCGWindowLayer] intValue] != 0) continue;
    CGRect rect{};
    if (!CGRectMakeWithDictionaryRepresentation(
            (__bridge CFDictionaryRef)info[(__bridge NSString*)kCGWindowBounds], &rect) ||
        rect.size.width < 540 || rect.size.height < 340) continue;
    rect.origin.y = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(rect);
    return rect;
  }
  return NSZeroRect;
}

NSRect GuideFrame(NSRect settings, NSRect visible) {
  // Centre on the detail pane, allowing for the sidebar. Prefer the space
  // just below Settings. On short displays keep the bottom + controls free.
  CGFloat x = NSMidX(settings) + 104 - kWidth / 2;
  CGFloat y = NSMinY(settings) - kHeight - 8;
  if (y < NSMinY(visible) + 6) {
    // Leave both the right-hand switches and the bottom toolbar accessible.
    x = MIN(x, NSMaxX(settings) - kWidth - 88);
    y = NSMinY(settings) + 62;
  }
  x = MAX(NSMinX(visible) + 6, MIN(x, NSMaxX(visible) - kWidth - 6));
  y = MAX(NSMinY(visible) + 6, MIN(y, NSMaxY(visible) - kHeight - 6));
  return NSMakeRect(round(x), round(y), kWidth, kHeight);
}

NSTextField* Label(NSString* value, NSRect frame, CGFloat size, NSFontWeight weight, NSColor* color) {
  NSTextField* label = [NSTextField labelWithString:value];
  label.frame = frame;
  label.font = [NSFont systemFontOfSize:size weight:weight];
  label.textColor = color;
  return label;
}
}  // namespace

@interface SkyDriveGuideCard : NSView
@end

@implementation SkyDriveGuideCard
- (void)drawRect:(NSRect)dirtyRect {
  NSBezierPath* shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, .5, .5)
                                                      xRadius:17 yRadius:17];
  [NSColor.windowBackgroundColor setFill];
  [shape fill];
  [NSColor.separatorColor setStroke];
  [shape stroke];
}
@end

@interface SkyDriveAppDragRow : NSView <NSDraggingSource>
@property(nonatomic, strong) NSURL* appURL;
@property(nonatomic, strong) NSImage* icon;
@end

@implementation SkyDriveAppDragRow
- (BOOL)acceptsFirstMouse:(NSEvent*)event { return YES; }
- (NSView*)hitTest:(NSPoint)point { return [super hitTest:point] ? self : nil; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.openHandCursor]; }
- (void)drawRect:(NSRect)dirtyRect {
  NSBezierPath* shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, .5, .5)
                                                      xRadius:10 yRadius:10];
  [[NSColor.labelColor colorWithAlphaComponent:.055] setFill];
  [shape fill];
  [NSColor.separatorColor setStroke];
  [shape stroke];
}
- (void)mouseDown:(NSEvent*)event {
  // Let AppKit own the drag. The NSURL writer supplies the same file URL
  // as dragging this running copy of SkyDrive.app from Finder.
  NSDraggingItem* item = [[NSDraggingItem alloc] initWithPasteboardWriter:self.appURL];
  NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
  [item setDraggingFrame:NSMakeRect(point.x - 20, point.y - 20, 40, 40) contents:self.icon];
  [self beginDraggingSessionWithItems:@[item] event:event source:self];
}
- (NSDragOperation)draggingSession:(NSDraggingSession*)session
    sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
  return context == NSDraggingContextOutsideApplication
      ? NSDragOperationCopy | NSDragOperationLink | NSDragOperationGeneric : NSDragOperationNone;
}
@end

@interface SkyDrivePermissionPanel : NSPanel
- (instancetype)initForPane:(MacPermissionPane)pane appURL:(NSURL*)appURL;
@end

@implementation SkyDrivePermissionPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
- (instancetype)initForPane:(MacPermissionPane)pane appURL:(NSURL*)appURL {
  self = [super initWithContentRect:NSMakeRect(0, 0, kWidth, kHeight)
      styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
      backing:NSBackingStoreBuffered defer:NO];
  if (!self) return nil;
  self.releasedWhenClosed = NO;
  self.hidesOnDeactivate = NO;
  self.opaque = NO;
  self.backgroundColor = NSColor.clearColor;
  self.level = NSFloatingWindowLevel;
  self.hasShadow = YES;
  self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace |
      NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;

  SkyDriveGuideCard* card = [[SkyDriveGuideCard alloc] initWithFrame:self.contentView.bounds];
  self.contentView = card;

  NSImageView* arrow = [NSImageView imageViewWithImage:
      [NSImage imageWithSystemSymbolName:@"arrow.up.circle.fill" accessibilityDescription:nil]];
  arrow.frame = NSMakeRect(15, 66, 32, 32);
  arrow.imageScaling = NSImageScaleProportionallyUpOrDown;
  arrow.contentTintColor = NSColor.systemBlueColor;
  [card addSubview:arrow];
  const bool screen = pane == MacPermissionPane::ScreenRecording;
  NSString* heading = screen ? @"Drag SkyDrive into the Screen Recording list"
                             : @"Drag SkyDrive into the Accessibility list";
  [card addSubview:Label(heading, NSMakeRect(55, 82, 373, 20), 15, NSFontWeightSemibold, NSColor.labelColor)];
  [card addSubview:Label(screen ? @"Already listed? Turn it on. Reopen SkyDrive if asked."
                                : @"Already listed? Turn it on to control your Mac.",
                         NSMakeRect(55, 62, 384, 17), 12, NSFontWeightRegular, NSColor.secondaryLabelColor)];
  NSButton* close = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"xmark.circle.fill"
      accessibilityDescription:@"Dismiss SkyDrive guide"] target:self action:@selector(orderOut:)];
  close.frame = NSMakeRect(kWidth - 38, 77, 26, 26);
  close.bordered = NO;
  close.contentTintColor = NSColor.secondaryLabelColor;
  close.toolTip = @"Dismiss guide";
  [card addSubview:close];

  SkyDriveAppDragRow* row = [[SkyDriveAppDragRow alloc] initWithFrame:NSMakeRect(12, 11, kWidth - 24, 44)];
  row.appURL = appURL;
  row.accessibilityElement = YES;
  row.accessibilityRole = NSAccessibilityImageRole;
  row.accessibilityLabel = @"SkyDrive app";
  row.accessibilityHelp = @"Drag to add SkyDrive, or use the plus button in System Settings.";
  NSBundle* bundle = [NSBundle bundleWithURL:appURL];
  NSString* file = [bundle objectForInfoDictionaryKey:@"CFBundleIconFile"];
  NSURL* iconURL = file.length ? [bundle URLForResource:file withExtension:nil] : nil;
  row.icon = (iconURL ? [[NSImage alloc] initWithContentsOfURL:iconURL] : nil)
      ?: [NSWorkspace.sharedWorkspace iconForFile:appURL.path];
  row.toolTip = @"Drag SkyDrive into the list, or use the + button in System Settings.";
  NSImageView* icon = [NSImageView imageViewWithImage:row.icon];
  icon.imageScaling = NSImageScaleProportionallyUpOrDown;
  icon.frame = NSMakeRect(10, 5, 34, 34);
  [row addSubview:icon];
  [row addSubview:Label(@"SkyDrive", NSMakeRect(52, 12, 160, 20), 15, NSFontWeightMedium, NSColor.labelColor)];
  NSTextField* hint = Label(@"Drag to add", NSMakeRect(314, 13, 113, 18), 13, NSFontWeightMedium, NSColor.secondaryLabelColor);
  hint.alignment = NSTextAlignmentRight;
  [row addSubview:hint];
  [card addSubview:row];
  return self;
}
@end

namespace crossdesk {
namespace {
struct PermissionGuide {
  MacPermissionPane pane{};
  NSTimeInterval expires = 0;
  SkyDrivePermissionPanel* panel = nil;

  void Dismiss() {
    [panel orderOut:nil];
    panel = nil;
    expires = 0;
  }
};
PermissionGuide guide;
}  // namespace

void DismissMacPermissionGuide() {
  if (NSThread.isMainThread) guide.Dismiss();
}

void ArmMacPermissionGuide(MacPermissionPane pane) {
  guide.Dismiss();
  // A command-line development binary is not a draggable app.
  if (![NSBundle.mainBundle.bundleURL.pathExtension isEqualToString:@"app"]) return;
  guide.pane = pane;
  guide.expires = NSProcessInfo.processInfo.systemUptime + kOpenTimeout;
}

void UpdateMacPermissionGuide(bool screenGranted, bool accessibilityGranted) {
  if (!NSThread.isMainThread || !guide.expires) return;
  const auto now = NSProcessInfo.processInfo.systemUptime;
  const bool granted = guide.pane == MacPermissionPane::ScreenRecording ? screenGranted : accessibilityGranted;
  if (granted || now >= guide.expires || (guide.panel && !guide.panel.visible)) {
    guide.Dismiss();
    return;
  }
  NSRunningApplication* front = NSWorkspace.sharedWorkspace.frontmostApplication;
  if (![front.bundleIdentifier isEqualToString:@"com.apple.systempreferences"]) {
    if (guide.panel || (front && front.processIdentifier != NSProcessInfo.processInfo.processIdentifier &&
                        front.activationPolicy == NSApplicationActivationPolicyRegular)) {
      guide.Dismiss();
    }
    return;
  }
  const NSRect settings = SettingsFrame(front.processIdentifier);
  if (NSIsEmptyRect(settings)) {
    if (guide.panel) guide.Dismiss();
    return;
  }
  NSScreen* display = nil;
  CGFloat best = 0;
  for (NSScreen* screen in NSScreen.screens) {
    NSRect overlap = NSIntersectionRect(screen.frame, settings);
    CGFloat area = NSWidth(overlap) * NSHeight(overlap);
    if (area > best) { best = area; display = screen; }
  }
  if (!display) { guide.Dismiss(); return; }
  if (!guide.panel) {
    guide.panel = [[SkyDrivePermissionPanel alloc] initForPane:guide.pane appURL:NSBundle.mainBundle.bundleURL];
    guide.expires = now + kGuideTimeout;
  }
  const NSRect frame = GuideFrame(settings, display.visibleFrame);
  if (!NSEqualRects(guide.panel.frame, frame)) [guide.panel setFrame:frame display:YES];
  if (!guide.panel.visible) [guide.panel orderFrontRegardless];
}
}  // namespace crossdesk

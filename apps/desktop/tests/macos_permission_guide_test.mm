// Standalone AppKit test. No visible windows, live drags or permission requests.
// xcrun clang++ -std=c++20 -fobjc-arc -framework AppKit -framework CoreGraphics
//   apps/desktop/tests/macos_permission_guide_test.mm -o /tmp/test-guide
#import "../src/platform/macos/gui/runtime/mac_permission_guide.mm"

#include <cassert>

// Intercept the drag before AppKit touches a real pasteboard or drop target.
@interface TestDragRow : SkyDriveAppDragRow
@property(nonatomic, strong) NSDraggingItem* captured;
@end
@implementation TestDragRow
- (NSDraggingSession*)beginDraggingSessionWithItems:(NSArray<NSDraggingItem*>*)items
    event:(NSEvent*)event source:(id<NSDraggingSource>)source {
  assert(items.count == 1 && source == self);
  self.captured = items.firstObject;
  return nil;
}
@end

int main() {
  @autoreleasepool {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    NSRect settings = NSMakeRect(130, 280, 720, 540);
    NSRect screen = NSMakeRect(0, 48, 1440, 830);
    NSRect frame = GuideFrame(settings, screen);
    assert(NSContainsRect(screen, frame) && NSMaxY(frame) < NSMinY(settings));
    settings = NSMakeRect(-1230, 85, 710, 600);
    screen = NSMakeRect(-1280, 60, 1280, 710);
    frame = GuideFrame(settings, screen);
    assert(NSContainsRect(screen, frame));
    assert(NSMinY(frame) > NSMinY(settings) + 50);
    assert(NSMaxX(frame) < NSMaxX(settings) - 70);
    screen = NSMakeRect(0, 900, 1080, 870);
    assert(NSContainsRect(screen, GuideFrame(NSMakeRect(730, 960, 700, 630), screen)));

    NSURL* url = [NSURL fileURLWithPath:@"/Applications/SkyDrive.app" isDirectory:YES];
    for (int i = 0; i < 2; ++i) {
      auto pane = i ? MacPermissionPane::Accessibility : MacPermissionPane::ScreenRecording;
      SkyDrivePermissionPanel* panel = [[SkyDrivePermissionPanel alloc] initForPane:pane appURL:url];
      assert(!panel.visible && !panel.canBecomeKeyWindow && !panel.hidesOnDeactivate);
      assert(panel.styleMask & NSWindowStyleMaskNonactivatingPanel);
      SkyDriveAppDragRow* row = (SkyDriveAppDragRow*)panel.contentView.subviews.lastObject;
      assert([row isKindOfClass:SkyDriveAppDragRow.class] && [row.appURL isEqual:url]);
      assert([row hitTest:NSMakePoint(30, 26)] == row);
      assert([row hitTest:NSMakePoint(360, 26)] == row);
      assert([row hitTest:NSMakePoint(30, 80)] == nil);
      for (NSView* v in panel.contentView.subviews) {
        if ([v isKindOfClass:NSTextField.class]) assert(v.fittingSize.width <= v.frame.size.width);
      }
      TestDragRow* test = [[TestDragRow alloc] initWithFrame:row.frame];
      test.appURL = row.appURL;
      test.icon = row.icon;
      [panel.contentView addSubview:test];
      [test mouseDown:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
          location:NSMakePoint(30,26) modifierFlags:0 timestamp:1 windowNumber:panel.windowNumber
          context:nil eventNumber:1 clickCount:1 pressure:1]];
      assert([test.captured.item isEqual:url]);
      assert([url pasteboardPropertyListForType:NSPasteboardTypeFileURL]);
      NSDraggingSession* session = nil;
      auto mask = [test draggingSession:session sourceOperationMaskForDraggingContext:NSDraggingContextOutsideApplication];
      assert((mask & NSDragOperationCopy) && !(mask & (NSDragOperationMove | NSDragOperationDelete)));
      crossdesk::guide.pane = pane;
      crossdesk::guide.expires = NSProcessInfo.processInfo.systemUptime + 10;
      crossdesk::UpdateMacPermissionGuide(!i, i);
      assert(!crossdesk::guide.expires);
      crossdesk::guide.expires = NSProcessInfo.processInfo.systemUptime - 1;
      crossdesk::UpdateMacPermissionGuide(false, false);
      assert(!crossdesk::guide.expires);
    }
  }
}

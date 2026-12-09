#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>

/// Read a focused window or its geometry through macOS Accessibility.
static id attribute(AXUIElementRef element, CFStringRef name) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(element, name, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

/// Convert AppKit screen coordinates to the top-left origin used by Accessibility.
static CGRect accessibilityRect(NSRect frame, CGFloat primaryTop) {
    return CGRectMake(NSMinX(frame), primaryTop - NSMaxY(frame), frame.size.width, frame.size.height);
}

/// Choose the screen containing the largest portion of the window, excluding the Dock and menu bar.
static CGRect usableArea(CGRect window) {
    NSArray<NSScreen *> *screens = NSScreen.screens;
    if (!screens.count) return CGRectZero;
    CGFloat primaryTop = NSMaxY(screens.firstObject.frame);
    NSScreen *best = screens.firstObject;
    CGFloat bestArea = 0;
    for (NSScreen *screen in screens) {
        CGRect overlap = CGRectIntersection(window, accessibilityRect(screen.frame, primaryTop));
        CGFloat area = CGRectIsNull(overlap) ? 0 : overlap.size.width * overlap.size.height;
        if (area > bestArea) {
            best = screen;
            bestArea = area;
        }
    }
    return accessibilityRect(best.visibleFrame, primaryTop);
}

/// Apply the placement to the front application's focused window.
static BOOL placeWindow(BOOL bottom) {
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!front || !AXIsProcessTrusted()) return NO;
    AXUIElementRef app = AXUIElementCreateApplication(front.processIdentifier);
    id focused = attribute(app, kAXFocusedWindowAttribute);
    CFRelease(app);
    if (!focused) return NO;
    AXUIElementRef win = (__bridge AXUIElementRef)focused;
    if ([attribute(win, CFSTR("AXFullScreen")) boolValue]) return NO;
    id position = attribute(win, kAXPositionAttribute);
    id size = attribute(win, kAXSizeAttribute);
    CGRect current;
    if (!position || !size ||
        !AXValueGetValue((__bridge AXValueRef)position, kAXValueCGPointType, &current.origin) ||
        !AXValueGetValue((__bridge AXValueRef)size, kAXValueCGSizeType, &current.size)) return NO;

    CGRect area = usableArea(current);
    if (CGRectIsEmpty(area)) return NO;
    CGFloat left = round(area.size.width / 4);
    CGFloat middle = round(area.size.height / 2);
    CGPoint origin = CGPointMake(area.origin.x + left, area.origin.y + (bottom ? middle : 0));
    CGSize extent = CGSizeMake(round(3 * area.size.width / 4) - left,
                               bottom ? area.size.height - middle : middle);
    AXValueRef extentValue = AXValueCreate(kAXValueCGSizeType, &extent);
    AXValueRef originValue = AXValueCreate(kAXValueCGPointType, &origin);
    AXError resized = AXUIElementSetAttributeValue(win, kAXSizeAttribute, extentValue);
    AXError moved = resized == kAXErrorSuccess
        ? AXUIElementSetAttributeValue(win, kAXPositionAttribute, originValue) : resized;
    CFRelease(originValue);
    CFRelease(extentValue);
    return moved == kAXErrorSuccess;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *name = [NSString stringWithUTF8String:argv[0]].lastPathComponent;
        return placeWindow([name isEqualToString:@"bottom-center"]) ? EXIT_SUCCESS : EXIT_FAILURE;
    }
}

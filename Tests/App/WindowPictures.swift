#if HUSHMIND_QA
import AppKit
import ScreenCaptureKit

/// Captures only Hushmind's own windows, using the window server's composited pixels.
@MainActor enum WindowPictures {
    static func capture(_ title: String, at url: URL) async throws {
        guard let window = NSApp.windows.first(where: { $0.title == title && $0.isVisible }) else {
            throw AppVerification.Failure("window missing: " + title)
        }
        try await capture(window, at: url)
    }

    static func capture(_ window: NSWindow, at url: URL) async throws {
        try await Task.sleep(for: .milliseconds(450))
        let content = try await SCShareableContent.currentProcess
        guard let target = content.windows.first(where: { $0.windowID == window.windowNumber }) else {
            throw AppVerification.Failure("window not available for capture")
        }
        let filter = SCContentFilter(desktopIndependentWindow: target)
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width * window.backingScaleFactor)
        config.height = Int(window.frame.height * window.backingScaleFactor)
        // A detached child still animating offscreen can expand the
        // compositing bounds and shrink a plain page into a corner.
        config.includeChildWindows = window.attachedSheet != nil
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let shot = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        try NSBitmapImageRep(cgImage: shot).representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif

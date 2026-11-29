import AppKit
import CoreGraphics

struct TrackedWindow {
    let id: CGWindowID
    /// Frame in Cocoa global coordinates (origin bottom-left of the primary screen).
    let frame: CGRect
}

/// Reads on-screen application windows (layer 0) via CGWindowListCopyWindowInfo.
/// Window bounds and owner info are readable without Screen Recording permission.
@MainActor
final class WindowTracker {
    /// Front-to-back order, as reported by the window server.
    private(set) var windows: [TrackedWindow] = []

    private let myPID = Int(ProcessInfo.processInfo.processIdentifier)
    private let ignoredOwners: Set<String> = ["Window Server", "Dock", "Control Center", "Notification Center",
                                              "SystemUIServer", "Screenshot", "WindowManager"]

    func refresh() {
        guard let primary = NSScreen.screens.first else { windows = []; return }
        let primaryHeight = primary.frame.height
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return }

        var result: [TrackedWindow] = []
        result.reserveCapacity(list.count)
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            if let pid = info[kCGWindowOwnerPID as String] as? Int, pid == myPID { continue }
            if let owner = info[kCGWindowOwnerName as String] as? String, ignoredOwners.contains(owner) { continue }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha < 0.1 { continue }
            guard let number = info[kCGWindowNumber as String] as? Int,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  bounds.width >= 80, bounds.height >= 40 else { continue }
            // CG coordinates are top-left based; flip to Cocoa.
            let frame = CGRect(x: bounds.minX, y: primaryHeight - bounds.maxY, width: bounds.width, height: bounds.height)
            result.append(TrackedWindow(id: CGWindowID(number), frame: frame))
        }
        windows = result
    }

    func window(_ id: CGWindowID) -> TrackedWindow? {
        windows.first { $0.id == id }
    }
}

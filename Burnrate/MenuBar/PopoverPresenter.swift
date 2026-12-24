import AppKit
import SwiftUI

/// Shows SwiftUI content in a popover under a menu bar icon, and closes it
/// when the user clicks elsewhere. Used by the usage and network icons.
final class PopoverPresenter: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private let onOpen: () -> Void
    private let onClose: () -> Void
    private var eventMonitor: Any?

    init<Content: View>(content: Content, onOpen: @escaping () -> Void = {}, onClose: @escaping () -> Void = {}) {
        self.onOpen = onOpen
        self.onClose = onClose
        super.init()

        let hosting = NSHostingController(rootView: content)
        // Lets the popover grow and shrink with its content.
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    func toggle(from button: NSStatusBarButton) {
        if popover.isShown {
            close()
        } else {
            show(from: button)
        }
    }

    func close() {
        popover.performClose(nil)
    }

    private func show(from button: NSStatusBarButton) {
        onOpen()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)

        // Let the popover surface over a fullscreen app's Space instead of
        // just switching to the desktop Space without showing anything.
        if let window = popover.contentViewController?.view.window {
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.makeKey()
            fillArrow(of: window)
        }

        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.close()
            }
        }
    }

    /// The content only covers the popover's body. Paint the same color behind
    /// its frame so the arrow matches.
    private func fillArrow(of window: NSWindow) {
        guard let frameView = window.contentView?.superview else { return }
        let alreadyFilled = frameView.subviews.contains { $0 is PopoverSurfaceView }
        guard !alreadyFilled else { return }

        let surface = PopoverSurfaceView(frame: frameView.bounds)
        surface.autoresizingMask = [.width, .height]
        frameView.addSubview(surface, positioned: .below, relativeTo: window.contentView)
    }

    // MARK: - NSPopoverDelegate

    // Runs however the popover was closed, including by the system.
    func popoverDidClose(_ notification: Notification) {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
        onClose()
    }
}

private final class PopoverSurfaceView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        Theme.nsSurface.setFill()
        dirtyRect.fill()
    }
}

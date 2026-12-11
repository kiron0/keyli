import AppKit
import SwiftUI

open class NonActivatingPanel: NSPanel {
    public init(contentRect: NSRect, resizable: Bool = true) {
        var mask: NSWindow.StyleMask = [.nonactivatingPanel, .titled, .fullSizeContentView]
        if resizable {
            mask.insert(.resizable)
        }
        super.init(
            contentRect: contentRect,
            styleMask: mask,
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.becomesKeyOnlyIfNeeded = false
        self.hidesOnDeactivate = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = false
        self.isMovable = resizable
        self.animationBehavior = .utilityWindow
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            self.standardWindowButton(button)?.isHidden = true
        }
        if resizable {
            self.minSize = NSSize(width: KeyliConstants.minFloatingWidth, height: KeyliConstants.minFloatingHeight)
        }
    }

    private static let headerBand: CGFloat = 30
    private static let edgeInset: CGFloat = 6
    private weak var headerTarget: NSView?

    open override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            if let target = headerView(at: event), !target.mouseDownCanMoveWindow {
                headerTarget = target
                target.mouseDown(with: event)
                return
            }
        case .leftMouseDragged:
            if let target = headerTarget {
                target.mouseDragged(with: event)
                return
            }
        case .leftMouseUp:
            if let target = headerTarget {
                headerTarget = nil
                target.mouseUp(with: event)
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }

    private func headerView(at event: NSEvent) -> NSView? {
        guard let content = contentView else { return nil }
        let point = content.convert(event.locationInWindow, from: nil)
        let bounds = content.bounds
        let fromTop = content.isFlipped ? point.y : bounds.height - point.y
        guard fromTop >= 0, fromTop < Self.headerBand,
              point.x > bounds.minX + Self.edgeInset, point.x < bounds.maxX - Self.edgeInset,
              fromTop > Self.edgeInset else { return nil }
        return content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)
    }

    open override var canBecomeKey: Bool {
        return false
    }

    open override var canBecomeMain: Bool {
        return false
    }
}

final class PanelHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { false }
}

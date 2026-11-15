import AppKit

/// Owns the floating panel: places it on the left/right edge or freely, and handles drag + snap.
/// shortcut: the bar always lives on the primary screen (the one with the menu bar); add per-screen placement if needed.
@MainActor final class BarController {
    let view = BarView()
    private let panel: NSPanel
    private let settings: Settings
    private var grabOffset = NSPoint.zero
    private let snapDistance: CGFloat = 40

    init(settings: Settings) {
        self.settings = settings
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 130, height: 600),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.contentView = view
        view.onDragBegan = { [weak self] in self?.dragBegan() }
        view.onDragMoved = { [weak self] in self?.dragMoved() }
        view.onDragEnded = { [weak self] in self?.dragEnded() }
    }

    private var screen: NSScreen? { NSScreen.screens.first }

    /// Applies visibility, edge and width from the settings.
    func layout() {
        guard settings.barVisible, let vf = screen?.visibleFrame else {
            view.clearHover() // an ordered-out window gets no mouseExited
            panel.orderOut(nil)
            return
        }
        let w = CGFloat(settings.width)
        let frame: NSRect
        switch settings.edge {
        case .left: frame = NSRect(x: vf.minX, y: vf.minY, width: w, height: vf.height)
        case .right: frame = NSRect(x: vf.maxX - w, y: vf.minY, width: w, height: vf.height)
        case .free:
            let h = freeHeight(vf)
            // Default off-centre, so it doesn't cover the (centred) settings window.
            let origin = settings.freeOrigin ?? NSPoint(x: vf.maxX - w - snapDistance * 2, y: vf.midY - h / 2)
            frame = clamp(NSRect(origin: origin, size: NSSize(width: w, height: h)), to: vf)
        }
        let free = settings.edge == .free
        view.rounded = free
        panel.hasShadow = free
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        panel.orderFrontRegardless()
    }

    private func freeHeight(_ vf: NSRect) -> CGFloat { (vf.height * 0.7).rounded() }

    private func clamp(_ r: NSRect, to vf: NSRect) -> NSRect {
        var r = r
        r.origin.x = min(max(r.minX, vf.minX), vf.maxX - r.width)
        r.origin.y = min(max(r.minY, vf.minY), vf.maxY - r.height)
        return r
    }

    private func dragBegan() {
        let m = NSEvent.mouseLocation
        if settings.edge != .free, let vf = screen?.visibleFrame {
            // Detach from the edge: shrink to the free size, keeping the grabbed spot under the cursor.
            let f = panel.frame
            let h = freeHeight(vf)
            let rel = (m.y - f.minY) / max(f.height, 1)
            view.rounded = true
            panel.hasShadow = true // set before the resize so the shadow is built from the rounded shape
            panel.setFrame(NSRect(x: f.minX, y: m.y - rel * h, width: f.width, height: h), display: true)
        }
        grabOffset = NSPoint(x: m.x - panel.frame.minX, y: m.y - panel.frame.minY)
    }

    private func dragMoved() {
        let m = NSEvent.mouseLocation
        panel.setFrameOrigin(NSPoint(x: m.x - grabOffset.x, y: m.y - grabOffset.y))
    }

    private func dragEnded() {
        guard let vf = screen?.visibleFrame else { return }
        let f = panel.frame
        if f.minX - vf.minX < snapDistance {
            settings.edge = .left
        } else if vf.maxX - f.maxX < snapDistance {
            settings.edge = .right
        } else {
            settings.freeOrigin = clamp(f, to: vf).origin
            settings.edge = .free
        }
        layout()
    }
}

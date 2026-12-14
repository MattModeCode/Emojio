import AppKit

/// Draw the query and results together so updating the selection never
/// tears down the underlying material or restarts its appearance transition.
private final class ResultsView: NSView {
    static let width: CGFloat = 326
    static let header: CGFloat = 44
    static let row: CGFloat = 40
    static let footer: CGFloat = 38
    var hits: [Hit] = []
    var query = ""
    var index = 0
    override var isFlipped: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let width = bounds.width
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let muted: NSColor = contrast ? .labelColor : .secondaryLabelColor
        let accent = NSColor.controlAccentColor
        func label(_ text: String, _ rect: NSRect, _ size: CGFloat, _ colour: NSColor,
                   _ weight: NSFont.Weight = .regular, _ alignment: NSTextAlignment = .left) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = alignment
            paragraph.lineBreakMode = .byTruncatingTail
            let font = NSFont.systemFont(ofSize: size, weight: weight)
            let height = ceil(font.ascender - font.descender + font.leading)
            let box = NSRect(x: rect.minX, y: floor(rect.midY - height / 2),
                             width: rect.width, height: height + 2)
            (text as NSString).draw(in: box, withAttributes: [
                .font: font, .foregroundColor: colour, .paragraphStyle: paragraph
            ])
        }
        func symbol(_ name: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
            let config = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
                .applying(.init(hierarchicalColor: muted))
            guard let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return }
            icon.draw(in: NSRect(x: x, y: floor(y - icon.size.height / 2),
                                 width: icon.size.width, height: icon.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        func cap(_ text: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, selected: Bool = false) {
            let rect = NSRect(x: x, y: y - 9, width: w, height: 18)
            let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
            let ink: NSColor = selected ? .alternateSelectedControlTextColor : muted
            ink.withAlphaComponent(selected ? 0.2 : 0.09).setFill()
            path.fill()
            if contrast { ink.setStroke(); path.stroke() }
            label(text, rect, 11, ink, .semibold, .center)
        }

        symbol("magnifyingglass", 17, 23, 13)
        label(query.isEmpty ? ":" : query, NSRect(x: 41, y: 2, width: 194, height: 42),
              15, .labelColor, .medium)
        label("Emojio", NSRect(x: width - 83, y: 2, width: 64, height: 42),
              12, muted, .medium, .right)
        if hits.isEmpty {
            label("No matches", NSRect(x: 12, y: Self.header, width: width - 24, height: Self.row),
                  14, muted, .regular, .center)
        }
        for (i, item) in hits.enumerated() {
            let selected = i == index
            let y = Self.header + CGFloat(i) * Self.row
            let ink: NSColor = selected ? .alternateSelectedControlTextColor : .labelColor
            if selected {
                let rect = NSRect(x: 7, y: y, width: width - 14, height: Self.row)
                let shape = NSBezierPath(roundedRect: rect, xRadius: 13, yRadius: 13)
                accent.setFill()
                shape.fill()
                if contrast { NSColor.labelColor.setStroke(); shape.stroke() }
                cap("Tab", width - 57, y + 20, 37, selected: true)
            }
            label(item.glyph, NSRect(x: 13, y: y, width: 40, height: Self.row), 22, ink, .regular, .center)
            label(":\(item.name):", NSRect(x: 59, y: y, width: width - (selected ? 124 : 78),
                                          height: Self.row), 14, ink, selected ? .semibold : .regular)
        }
        let mid = bounds.height - 20
        if !hits.isEmpty {
            cap("↑", 17, mid, 19)
            cap("↓", 39, mid, 19)
            label("Choose", NSRect(x: 65, y: mid - 10, width: 80, height: 20), 12, muted)
        }
        cap("esc", width - 101, mid, 29)
        label("Dismiss", NSRect(x: width - 65, y: mid - 10, width: 60, height: 20), 12, muted)
    }
}

final class Picker {
    let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: ResultsView.width, height: 282),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let content = ResultsView()
    private let radius: CGFloat = 22

    init() {
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityLabel("Emojio suggestions")
        content.setAccessibilityElement(true)
        content.setAccessibilityRole(.group)
        content.autoresizingMask = [.width, .height]
        installMaterial()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(installMaterial),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    @objc private func installMaterial() {
        content.removeFromSuperview()
        content.frame = NSRect(origin: .zero, size: panel.frame.size)
        if #available(macOS 26.0, *), !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            let glass = NSGlassEffectView(frame: content.frame)
            glass.cornerRadius = radius
            glass.style = .regular
            glass.contentView = content
            panel.contentView = glass
        } else {
            let effect = NSVisualEffectView(frame: content.frame)
            effect.material = .popover
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = radius
            effect.layer?.masksToBounds = true
            effect.addSubview(content)
            panel.contentView = effect
        }
        content.needsDisplay = true
    }

    func hide() {
        panel.orderOut(nil)
        content.hits = []
        content.query = ""
        content.setAccessibilityLabel("Emojio suggestions")
        content.setAccessibilityValue(nil)
    }

    func show(_ rows: [Hit], at point: NSPoint, query: String? = nil, selection: Int = 0) {
        guard let screen = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame
            else { hide(); return }
        content.query = query ?? ":"
        content.hits = rows
        content.index = rows.indices.contains(selection) ? selection : 0
        let width = ResultsView.width
        let height = ResultsView.header + ResultsView.row * CGFloat(max(1, rows.count)) + ResultsView.footer
        let x = min(max(screen.minX + 6, point.x - 16), screen.maxX - width - 6)
        let below = point.y - height - 7
        let y = below >= screen.minY + 6 ? below : min(screen.maxY - height - 6, point.y + 30)
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: false)
        content.needsDisplay = true
        if !panel.isVisible { panel.orderFrontRegardless() }
        let message = rows.isEmpty ? "No matches" :
            "\(rows[content.index].name), \(content.index + 1) of \(rows.count). Tab to insert."
        let options = rows.enumerated().map { i, hit in
            let prefix = i == content.index ? "Selected, " : ""
            return "\(prefix)\(hit.name) \(hit.glyph)"
        }
        content.setAccessibilityLabel("Emojio suggestions for \(content.query)")
        content.setAccessibilityValue(options.isEmpty ? "No matches" : options.joined(separator: ", "))
        let announcement = rows.isEmpty ? "\(content.query), no matches" : message
        NSAccessibility.post(element: panel, notification: .announcementRequested,
            userInfo: [.announcement: announcement, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
}

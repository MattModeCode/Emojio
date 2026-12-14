import AppKit

final class Picker {
    let panel = NSPanel(contentRect: NSRect(x:0,y:0,width:312,height:215),
                        styleMask:[.borderless,.nonactivatingPanel], backing:.buffered, defer:false)
    var hits = [Hit]()
    var index = 0
    var query:String?
    var selected: Hit? { panel.isVisible && hits.indices.contains(index) ? hits[index] : nil }
    init() {
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityLabel("Emojio suggestions")
    }
    func hide() { panel.orderOut(nil); hits = []; index = 0 }
    func move(_ step:Int) {
        guard !hits.isEmpty else { return }
        index = (index + step + hits.count) % hits.count
        render()
    }
    func show(_ rows:[Hit], at point:NSPoint, query:String? = nil) {
        self.query = query
        guard !rows.isEmpty || query != nil else { hide(); return }
        hits = rows
        index = 0
        let h = CGFloat(rows.count * 38 + 42)
        let screen = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main!).visibleFrame
        let x = min(max(screen.minX+6,point.x-16),screen.maxX-318)
        let y = point.y-h-5 < screen.minY ? min(screen.maxY-h,point.y+30) : point.y-h-5
        panel.setFrame(NSRect(x:x,y:y,width:312,height:h), display:false)
        render()
        panel.orderFrontRegardless()
    }
    func render() {
        let base = NSView(frame:NSRect(origin:.zero,size:panel.frame.size))
        base.wantsLayer = true
        base.layer?.cornerRadius = 15
        base.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        base.layer?.borderWidth = 1
        base.layer?.borderColor = NSColor.separatorColor.cgColor
        func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ size:CGFloat,_ colour:NSColor,_ bold:Bool = false) {
            let field = NSTextField(labelWithString:text)
            field.font = .systemFont(ofSize:size, weight:bold ? .semibold : .regular)
            field.textColor = colour
            field.lineBreakMode = .byTruncatingTail
            field.frame = NSRect(x:x,y:y,width:w,height:ceil(size*1.35))
            field.setAccessibilityLabel(text)
            base.addSubview(field)
        }
        for (i,item) in hits.enumerated() {
            let y = base.frame.height-43-CGFloat(i*38)
            if i == index {
                let bg = NSView(frame:NSRect(x:6,y:y,width:300,height:36))
                bg.wantsLayer = true
                bg.layer?.cornerRadius = 10
                bg.layer?.backgroundColor = NSColor(srgbRed:0.16,green:0.26,blue:0.70,alpha:1).cgColor
                base.addSubview(bg)
                label("Tab",263,y+10,38,12,.white,true)
            }
            let colour:NSColor = i == index ? .white : .labelColor
            label(item.glyph,16,y+3,36,21,colour)
            label(":"+item.name+":",55,y+8,202,14,colour,i == index)
        }
        label(query ?? "Emojio",16,9,120,11,.secondaryLabelColor,true)
        label("↑ ↓  Choose      Esc  Dismiss",141,9,166,11,.secondaryLabelColor)
        panel.contentView = base
        if let item = selected {
            NSAccessibility.post(element:panel, notification:.announcementRequested,
                userInfo:[.announcement:item.name,.priority:NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }
}

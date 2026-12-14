import AppKit
let dir = "build/Emojio.iconset/"
try FileManager.default.createDirectory(atPath:dir,withIntermediateDirectories:true)
for points in [16,32,128,256,512] {
    for scale in 1...2 {
        let size = points * scale
        let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:image)
        let factor = CGFloat(size)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:factor,y:factor)
        func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: alpha)
        }
        let bounds = NSRect(x: 92, y: 92, width: 840, height: 840)
        let plate = NSBezierPath(roundedRect: bounds, xRadius: 190, yRadius: 190)
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: rgb(0x071838, 0.26).cgColor)
        rgb(0x1754ce).setFill()
        plate.fill()
        context.restoreGState()
        plate.addClip()
        NSGradient(colors: [rgb(0x79f4ff), rgb(0x239dfc), rgb(0x185af4), rgb(0x3530c8)])!
            .draw(in: plate, angle: -65)
        // A curved lens catches the light along the top and left edges.
        let lens = NSBezierPath(ovalIn: NSRect(x: -240, y: 426, width: 1240, height: 930))
        NSGradient(starting: rgb(0xffffff, 0.36), ending: rgb(0xffffff, 0.02))!
            .draw(in: lens, angle: -84)
        let rim = NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 5), xRadius: 185, yRadius: 185)
        rim.lineWidth = 10
        rgb(0xffffff, 0.30).setStroke()
        rim.stroke()

        // The colon and parenthesis stay distinct even at Finder's smallest size.
        let mark = NSBezierPath()
        for y in [326, 552] {
            mark.appendOval(in: NSRect(x: 274, y: y, width: 146, height: 146))
        }
        let arc = NSBezierPath()
        arc.move(to: NSPoint(x: 547, y: 746))
        arc.curve(to: NSPoint(x: 547, y: 278),
                  controlPoint1: NSPoint(x: 774, y: 659),
                  controlPoint2: NSPoint(x: 774, y: 365))
        arc.lineWidth = 122
        arc.lineCapStyle = .round
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -16), blur: 25, color: rgb(0x092679, 0.48).cgColor)
        NSColor.white.setFill()
        mark.fill()
        rgb(0xffcc38).setStroke()
        arc.stroke()
        context.restoreGState()
        NSGradient(starting: rgb(0xc5e8ff), ending: .white)!.draw(in: mark, angle: 85)
        context.saveGState()
        let stroke = CGMutablePath()
        stroke.move(to: CGPoint(x: 547, y: 746))
        stroke.addCurve(to: CGPoint(x: 547, y: 278), control1: CGPoint(x: 774, y: 659), control2: CGPoint(x: 774, y: 365))
        context.addPath(stroke.copy(strokingWithWidth: 122, lineCap: .round, lineJoin: .round, miterLimit: 1))
        context.clip()
        NSGradient(colors: [rgb(0xff9e0b), rgb(0xffdc39), rgb(0xfff5a0)])!
            .draw(in: NSRect(x: 440, y: 214, width: 390, height: 600), angle: 82)
        context.restoreGState()
        NSGraphicsContext.restoreGraphicsState()
        try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:dir+"icon_\(points)x\(points)"+(scale == 2 ? "@2x" : "")+".png"))
    }
}

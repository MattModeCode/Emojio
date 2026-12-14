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
        let plate = NSBezierPath(roundedRect:NSRect(x:82,y:82,width:860,height:860),xRadius:202,yRadius:202)
        NSGradient(starting:NSColor(srgbRed:0.17,green:0.14,blue:0.65,alpha:1),ending:NSColor(srgbRed:0.36,green:0.52,blue:1,alpha:1))!.draw(in:plate,angle:70)
        NSColor.white.set()
        for y in [405,640] {
            NSBezierPath(ovalIn:NSRect(x:277,y:y,width:144,height:144)).fill()
        }
        let arc = NSBezierPath()
        arc.move(to:NSPoint(x:552,y:753))
        arc.curve(to:NSPoint(x:552,y:271),controlPoint1:NSPoint(x:780,y:680),controlPoint2:NSPoint(x:780,y:344))
        arc.lineWidth = 118
        arc.lineCapStyle = .round
        NSColor(srgbRed:1,green:0.85,blue:0.36,alpha:1).set()
        arc.stroke()
        NSGraphicsContext.restoreGraphicsState()
        try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:dir+"icon_\(points)x\(points)"+(scale == 2 ? "@2x" : "")+".png"))
    }
}

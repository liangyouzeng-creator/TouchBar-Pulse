import AppKit
let output=URL(fileURLWithPath:CommandLine.arguments[1])
for scale in [1,2] {
    for pt in [16,32,128,256,512] {
        let n=pt*scale
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let context=NSGraphicsContext(bitmapImageRep:bitmap)!
        NSGraphicsContext.current=context
        context.cgContext.scaleBy(x:CGFloat(n)/100,y:CGFloat(n)/100)
        let shape=NSBezierPath(roundedRect:NSRect(x:8,y:8,width:84,height:84),xRadius:20,yRadius:20)
        NSGradient(starting:NSColor(srgbRed:0.01,green:0.34,blue:0.36,alpha:1),ending:NSColor(srgbRed:0.12,green:0.75,blue:0.65,alpha:1))!.draw(in:shape,angle:72)
        let pulse=NSBezierPath()
        pulse.move(to:NSPoint(x:20,y:48))
        for (x,y) in [(33,48),(41,70),(52,29),(62,59),(68,48),(80,48)] { pulse.line(to:NSPoint(x:x,y:y)) }
        pulse.lineWidth=5
        pulse.lineCapStyle = .round
        pulse.lineJoinStyle = .round
        NSColor.white.setStroke()
        pulse.stroke()
        NSGraphicsContext.current=nil
        try bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("icon_\(pt)x\(pt)"+(scale==2 ? "@2x":"")+".png"))
    }
}

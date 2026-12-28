import AppKit

// Single source for the native 2x Touch Bar artwork and the editor's preview.
enum Ring {
    static let colors:[String:NSColor] = [
        "mint":NSColor(srgbRed:0.20,green:0.90,blue:0.72,alpha:1),
        "gold":.systemYellow, "red":.systemRed,
        "blue":NSColor(srgbRed:0.23,green:0.68,blue:1,alpha:1),
        "violet":NSColor(srgbRed:0.75,green:0.56,blue:1,alpha:1),
        "gray":.lightGray
    ]
    static func png(_ tone:String,_ step:Int)throws->String {
        guard let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:48,pixelsHigh:48,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
              let ctx=NSGraphicsContext(bitmapImageRep:rep)?.cgContext else {throw Failure("无法绘制圆环")}
        let tint=colors[tone] ?? .white
        let center=CGPoint(x:24,y:24)
        ctx.setLineWidth(5.5)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(tint.withAlphaComponent(0.25).cgColor)
        ctx.strokeEllipse(in:CGRect(x:5,y:5,width:38,height:38))
        if step>0 {
            ctx.setStrokeColor(tint.cgColor)
            ctx.addArc(center:center,radius:19,startAngle:.pi/2,endAngle:.pi/2-2 * .pi * CGFloat(step)/50,clockwise:true)
            ctx.strokePath()
        }
        rep.size=NSSize(width:24,height:24)
        guard let data=rep.representation(using:.png,properties:[:]) else {throw Failure("圆环图像编码失败")}
        return data.base64EncodedString()
    }
    static let images:Result<[String:[String:String]],Error> = Result {
        var frames=[String:[String:String]]()
        for tone in colors.keys {
            for step in 0...50 {frames["\(tone)\(step)"]=["base64":try png(tone,step)]}
        }
        return frames
    }
}

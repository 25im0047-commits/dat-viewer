import AppKit
let dir = URL(fileURLWithPath:CommandLine.arguments[1])
for pts in [16,32,128,256,512] {
    for scale in 1...2 {
        let n = pts*scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        let c = NSGraphicsContext.current!.cgContext
        c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let tile = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:190,yRadius:190)
        c.saveGState()
        c.setShadow(offset:.init(width:0,height:-10),blur:25,color:NSColor.black.withAlphaComponent(0.25).cgColor)
        NSColor.systemBlue.setFill(); tile.fill()
        c.restoreGState()
        NSGradient(starting:NSColor(srgbRed:0.08,green:0.29,blue:0.84,alpha:1),ending:NSColor(srgbRed:0.28,green:0.78,blue:1,alpha:1))!.draw(in:tile,angle:70)
        let page = NSBezierPath(roundedRect:.init(x:282,y:255,width:460,height:514),xRadius:52,yRadius:52)
        NSColor.white.setFill(); page.fill()
        let text = "DAT" as NSString
        let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:148,weight:.heavy),.foregroundColor:NSColor(srgbRed:0.07,green:0.34,blue:0.85,alpha:1)]
        text.draw(at:.init(x:(1024-text.size(withAttributes:attrs).width)/2,y:554),withAttributes:attrs)
        let flap = NSBezierPath()
        flap.move(to:.init(x:210,y:576));flap.line(to:.init(x:512,y:384));flap.line(to:.init(x:814,y:576))
        flap.line(to:.init(x:814,y:314));flap.curve(to:.init(x:748,y:248),controlPoint1:.init(x:814,y:278),controlPoint2:.init(x:784,y:248))
        flap.line(to:.init(x:276,y:248));flap.curve(to:.init(x:210,y:314),controlPoint1:.init(x:240,y:248),controlPoint2:.init(x:210,y:278));flap.close()
        NSColor(srgbRed:0.12,green:0.42,blue:0.92,alpha:1).setStroke()
        flap.lineWidth = 28;flap.lineJoinStyle = .round;flap.stroke()
        NSGradient(starting:.white,ending:NSColor(srgbRed:0.69,green:0.87,blue:1,alpha:1))!.draw(in:flap,angle:90)
        NSGraphicsContext.current = nil
        try rep.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("icon_\(pts)x\(pts)"+(scale==1 ? "":"@2x")+".png"))
    }
}

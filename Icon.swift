import AppKit
for size in [16,32,128,256,512] {
    for scale in 1...2 {
        let w = size*scale
        let bmp = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:w,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep:bmp)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x:CGFloat(w)/1024,y:CGFloat(w)/1024)
        let bg = NSBezierPath(roundedRect:NSRect(x:92,y:92,width:840,height:840),xRadius:198,yRadius:198)
        NSGradient(starting:NSColor(red:0.14,green:0.21,blue:0.28,alpha:1),ending:NSColor(red:0.04,green:0.08,blue:0.12,alpha:1))!.draw(in:bg,angle:-90)
        let mint = NSColor(red:0.31,green:0.93,blue:0.75,alpha:1)
        // Original controller silhouette. All positions use a 1024-point grid.
        let shell = NSBezierPath()
        shell.move(to: .init(x: 330, y: 669))
        shell.curve(to: .init(x: 694, y: 669), controlPoint1: .init(x: 434, y: 694), controlPoint2: .init(x: 590, y: 694))
        shell.curve(to: .init(x: 813, y: 371), controlPoint1: .init(x: 762, y: 656), controlPoint2: .init(x: 779, y: 540))
        shell.curve(to: .init(x: 695, y: 319), controlPoint1: .init(x: 831, y: 275), controlPoint2: .init(x: 750, y: 257))
        shell.line(to: .init(x: 619, y: 406))
        shell.line(to: .init(x: 405, y: 406))
        shell.line(to: .init(x: 329, y: 319))
        shell.curve(to: .init(x: 211, y: 371), controlPoint1: .init(x: 274, y: 257), controlPoint2: .init(x: 193, y: 275))
        shell.curve(to: .init(x: 330, y: 669), controlPoint1: .init(x: 245, y: 540), controlPoint2: .init(x: 262, y: 656))
        shell.close()
        mint.setFill()
        shell.fill()
        NSColor(red:0.08,green:0.15,blue:0.21,alpha:1).setFill()
        for rect in [NSRect(x:309,y:523,width:146,height:34), NSRect(x:365,y:467,width:34,height:146)] {
            NSBezierPath(roundedRect:rect,xRadius:14,yRadius:14).fill()
        }
        for (x,y) in [(576,517),(640,573)] {
            NSBezierPath(ovalIn: NSRect(x:x,y:y,width:54,height:54)).fill()
        }
        NSColor.white.setFill()
        let path = NSBezierPath()
        path.move(to:.init(x:574,y:495))
        for (x,y) in [(835,349),(726,316),(684,211)] { path.line(to:.init(x:x,y:y)) }
        path.close(); NSColor.black.withAlphaComponent(0.8).setStroke(); path.lineWidth = 25; path.lineJoinStyle = .round; path.stroke(); path.fill()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let url = URL(fileURLWithPath:CommandLine.arguments[1]+"/icon_\(size)x\(size)\(suffix).png")
        try bmp.representation(using:.png,properties:[:])!.write(to:url)
    }
}

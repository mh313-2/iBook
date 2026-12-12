import AppKit

// Original vector icon: two open pages, mint binding and connected knowledge nodes.
guard CommandLine.arguments.count == 2 else { exit(1) }
let size = 1024
guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0),
    let context = NSGraphicsContext(bitmapImageRep: bitmap) else { exit(1) }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
let cg = context.cgContext
cg.clear(CGRect(x: 0, y: 0, width: size, height: size))
func color(_ r: CGFloat,_ g: CGFloat,_ b: CGFloat,_ a: CGFloat = 1) -> CGColor {
    CGColor(red:r,green:g,blue:b,alpha:a)
}
let frame = CGRect(x:90,y:90,width:844,height:844)
let tile = CGPath(roundedRect:frame,cornerWidth:188,cornerHeight:188,transform:nil)
cg.setShadow(offset:CGSize(width:0,height:-15),blur:36,color:color(0,0,0,0.25))
cg.addPath(tile);cg.setFillColor(color(0.025,0.045,0.04));cg.fillPath()
cg.setShadow(offset:.zero,blur:0,color:nil)
cg.addPath(tile);cg.setStrokeColor(color(0.17,0.24,0.21));cg.setLineWidth(3);cg.strokePath()
let mint = color(0.28,0.84,0.60)
let page = color(0.90,0.95,0.92)
cg.setLineJoin(.round);cg.setLineCap(.round);cg.setLineWidth(27)
for direction in [-1.0,1.0] {
    let d = CGFloat(direction)
    let path = CGMutablePath()
    path.move(to:CGPoint(x:512,y:315))
    path.addQuadCurve(to:CGPoint(x:512+d*235,y:372),control:CGPoint(x:512+d*100,y:400))
    path.addLine(to:CGPoint(x:512+d*235,y:697))
    path.addQuadCurve(to:CGPoint(x:512,y:635),control:CGPoint(x:512+d*100,y:734))
    cg.addPath(path);cg.setStrokeColor(page);cg.strokePath()
}
cg.move(to:CGPoint(x:512,y:315));cg.addLine(to:CGPoint(x:512,y:635))
cg.setStrokeColor(mint);cg.setLineWidth(29);cg.strokePath()
let nodes = [CGPoint(x:512,y:480),CGPoint(x:395,y:552),CGPoint(x:629,y:552),CGPoint(x:395,y:450),CGPoint(x:629,y:450)]
cg.setLineWidth(13);cg.setStrokeColor(mint)
for p in nodes.dropFirst() {cg.move(to:nodes[0]);cg.addLine(to:p);cg.strokePath()}
cg.setFillColor(mint)
for (i,p) in nodes.enumerated() {let r:CGFloat=i==0 ? 28:19;cg.fillEllipse(in:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2))}
context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using:.png,properties:[:]) else {exit(1)}
try png.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))

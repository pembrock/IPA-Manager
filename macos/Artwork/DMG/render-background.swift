import AppKit
let size = NSSize(width: 720, height: 440)
let image = NSImage(size: size)
image.lockFocus()
NSGradient(colors: [NSColor(calibratedRed: 0.94, green: 0.96, blue: 1, alpha: 1), NSColor(calibratedRed: 0.86, green: 0.87, blue: 1, alpha: 1)])!.draw(in: NSRect(origin: .zero, size: size), angle: -35)
for (x,y,r,a) in [(80.0,360.0,140.0,0.08),(650,70,180,0.06)] {
 NSColor(calibratedRed: 0.38, green: 0.35, blue: 0.95, alpha: a).setFill()
 NSBezierPath(ovalIn: NSRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
}
func text(_ value: String, y: CGFloat, font: NSFont, color: NSColor) {
 let attr: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color]
 let s = (value as NSString).size(withAttributes:attr)
 (value as NSString).draw(at:NSPoint(x:(720-s.width)/2,y:y),withAttributes:attr)
}
text("IPA Manager", y: 354, font:.systemFont(ofSize:29,weight:.semibold), color:NSColor(calibratedRed:0.18,green:0.19,blue:0.40,alpha:1))
let arrow = NSBezierPath()
arrow.move(to:NSPoint(x:330,y:220)); arrow.line(to:NSPoint(x:390,y:220))
arrow.move(to:NSPoint(x:376,y:234)); arrow.line(to:NSPoint(x:390,y:220)); arrow.line(to:NSPoint(x:376,y:206))
arrow.lineWidth=3; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
NSColor(calibratedRed:0.38,green:0.36,blue:0.72,alpha:0.8).setStroke(); arrow.stroke()
text("Перетащите IPA Manager в Applications", y:65, font:.systemFont(ofSize:17,weight:.medium), color:NSColor(calibratedRed:0.29,green:0.30,blue:0.48,alpha:1))
image.unlockFocus()
let bitmap = NSBitmapImageRep(data:image.tiffRepresentation!)!
try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))

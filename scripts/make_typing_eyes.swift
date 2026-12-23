import AppKit
// Repaints only the eyes of the "technologist" pose so they look down at the laptop, in three frames
// (centre, left, right) used for the typing reaction. Run from the repo root: swift scripts/make_typing_eyes.swift
// The eye positions are measured for one Memoji; a different face may need the numbers below adjusted.
let assets = "InterestingNotch/Assets.xcassets/"
let src = NSImage(contentsOfFile: assets + "memoji_technologist.imageset/technologist.png")!
let crop = NSRect(x: 90, y: 420 - 320, width: 240, height: 180)  // face and top of laptop, bottom-up coords
func frame(_ name: String, dx: CGFloat) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 420, pixelsHigh: 420, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    src.draw(in: NSRect(x: 0, y: 0, width: 420, height: 420))
    for cx in [165.0, 254.5] {
        let cy = 420 - 238.0
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: NSRect(x: cx - 22, y: cy - 10.5, width: 44, height: 21)).addClip()
        NSColor(red: 0.97, green: 0.97, blue: 0.96, alpha: 1).setFill(); NSRect(x: cx - 30, y: cy - 20, width: 60, height: 40).fill()
        let ix = cx + dx, iy = cy - 5.5  // iris sits low: looking down
        NSColor(red: 0.42, green: 0.27, blue: 0.15, alpha: 1).setFill(); NSBezierPath(ovalIn: NSRect(x: ix - 12, y: iy - 12, width: 24, height: 24)).fill()
        NSColor.black.setFill(); NSBezierPath(ovalIn: NSRect(x: ix - 6.5, y: iy - 6.5, width: 13, height: 13)).fill()
        NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: ix - 6, y: iy + 2, width: 4.5, height: 4.5)).fill()
        // upper lid drops a little when looking down
        NSColor(red: 0.96, green: 0.80, blue: 0.42, alpha: 1).setFill(); NSRect(x: cx - 30, y: cy + 4.5, width: 60, height: 12).fill()
        NSColor(red: 0.04, green: 0.02, blue: 0, alpha: 1).setFill(); NSRect(x: cx - 30, y: cy + 2.5, width: 60, height: 2.5).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.current = nil
    let cg = rep.cgImage!.cropping(to: CGRect(x: 90, y: 140, width: 240, height: 180))!
    try! NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: assets + "memoji_" + name + ".imageset/" + name + ".png"))
}
frame("typing_c", dx: 0); frame("typing_l", dx: -8); frame("typing_r", dx: 8)
print("ok")

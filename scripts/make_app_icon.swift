// Turns media/logo.jpg into the app's icon and in-app logos, in the macOS icon shape
// (rounded square with a margin). Run from the repo root: swift scripts/make_app_icon.swift
import AppKit

let art = NSImage(contentsOfFile: "media/logo.jpg")!
let assets = "InterestingNotch/Assets.xcassets/"

func icon(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.imageInterpolation = .high
    let side = CGFloat(pixels), inset = side * 100 / 1024  // Apple's icon grid: 824 of 1024 is the shape
    let shape = NSRect(x: inset, y: inset, width: side - 2 * inset, height: side - 2 * inset)
    NSBezierPath(roundedRect: shape, xRadius: shape.width * 0.2237, yRadius: shape.width * 0.2237).addClip()
    art.draw(in: shape)
    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

// file name in AppIcon.appiconset -> pixel size (names are the upstream ones, so Contents.json is untouched)
let appIcon = ["2": 16, "5": 32, "6": 32, "11": 64, "12": 128, "13": 256, "7": 256, "8": 512, "9": 512, "10": 1024]
for (suffix, pixels) in appIcon {
    try! icon(pixels).write(to: URL(fileURLWithPath: "\(assets)AppIcon.appiconset/notch-stage-icon2 \(suffix).png"))
}
try! icon(256).write(to: URL(fileURLWithPath: "\(assets)logo.imageset/256-mac 1.png"))
try! icon(1024).write(to: URL(fileURLWithPath: "\(assets)logo2.imageset/InterestingNotch icon.png"))
print("wrote \(appIcon.count) app icon sizes and 2 in-app logos")

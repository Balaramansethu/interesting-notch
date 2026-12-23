// Draws the README's logo and GIFs from the app's own Memoji images. They are illustrations of each
// feature, not screen recordings. Run from the repo root: swift scripts/make_readme_gifs.swift
import AppKit
import ImageIO
import UniformTypeIdentifiers

let assets = "boringNotch/Assets.xcassets/"
func memoji(_ name: String) -> NSImage { NSImage(contentsOfFile: "\(assets)memoji_\(name).imageset/\(name).png")! }
let amber = NSColor(red: 0.96, green: 0.73, blue: 0.26, alpha: 1)
let cream = NSColor(red: 0.91, green: 0.84, blue: 0.66, alpha: 1)
let grey = NSColor(white: 0.6, alpha: 1)
let wall = NSColor(red: 0.11, green: 0.15, blue: 0.20, alpha: 1)

func frame(_ w: CGFloat, _ h: CGFloat, _ draw: () -> Void) -> CGImage {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 2), pixelsHigh: Int(h * 2), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: 2, y: 2)
    draw()
    NSGraphicsContext.current = nil
    return rep.cgImage!
}

func gif(_ name: String, _ frames: [(CGImage, Double)]) {
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "media/\(name).gif") as CFURL, UTType.gif.identifier as CFString, frames.count, nil)!
    CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for (image, delay) in frames {
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: delay]] as CFDictionary)
    }
    CGImageDestinationFinalize(dest)
}

func font(_ size: CGFloat, _ weight: NSFont.Weight, italic: Bool = false) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    return italic ? NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask) : base
}

func width(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular) -> CGFloat {
    ceil((s as NSString).size(withAttributes: [.font: font(size, weight)]).width)
}

func text(_ s: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .white, italic: Bool = false) {
    (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font(size, weight, italic: italic), .foregroundColor: color])
}

func fill(_ color: NSColor, _ rect: NSRect, radius: CGFloat = 0) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

func face(_ name: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat = 34) {
    memoji(name).draw(in: NSRect(x: x, y: y, width: size, height: size))
}

// A strip of menu bar with the notch. `left`/`right` are the widths of the areas beside the camera.
// `caption` is a line of small text under the notch.
let W: CGFloat = 600, H: CGFloat = 84, cam: CGFloat = 150, notchH: CGFloat = 36
func notch(left: CGFloat, right: CGFloat, caption: String = "", _ content: (_ leftX: CGFloat, _ rightX: CGFloat, _ y: CGFloat) -> Void = { _, _, _ in }) -> CGImage {
    frame(W, H) {
        fill(wall, NSRect(x: 0, y: 0, width: W, height: H), radius: 12)
        let x0 = W / 2 - cam / 2 - left
        fill(.black, NSRect(x: x0, y: H - notchH, width: left + cam + right, height: notchH + 12), radius: 12)
        content(x0, W / 2 + cam / 2, H - notchH)
        text(caption, (W - width(caption, size: 12)) / 2, 15, size: 12, color: NSColor(white: 0.78, alpha: 1))
    }
}

func banner(_ faceName: String, _ line: String, caption: String = "") -> CGImage {
    notch(left: 42, right: width(line, size: 11, weight: .semibold) + 20, caption: caption) { lx, rx, y in
        face(faceName, lx + 4, y + 1)
        text(line, rx + 6, y + 11, size: 11, weight: .semibold)
    }
}

let empty = notch(left: 14, right: 14)

// Logo, drawn from scratch: a stage with curtains and spotlights (a nod to the Boring Notch icon),
// starring a notch character that has clearly been to the gym.
func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func poly(_ points: [(CGFloat, CGFloat)]) -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: points[0].0, y: points[0].1))
    for p in points.dropFirst() { path.line(to: NSPoint(x: p.0, y: p.1)) }
    path.close()
    return path
}
/// Runs `draw` twice: as is, and mirrored left to right around x = 110 (the icon is 220 wide).
func mirrored(_ draw: () -> Void) {
    draw()
    NSGraphicsContext.saveGraphicsState()
    let flip = NSAffineTransform()
    flip.translateX(by: 220, yBy: 0)
    flip.scaleX(by: -1, yBy: 1)
    flip.concat()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}
func drawIcon() {
    let box = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 220, height: 220), xRadius: 50, yRadius: 50)
    NSGraphicsContext.saveGraphicsState()
    box.addClip()
    // back wall and glowing floor
    NSGradient(colors: [rgb(0x0c0613), rgb(0x2b1438)])!.draw(in: NSRect(x: 0, y: 0, width: 220, height: 220), angle: 90)
    NSGradient(colors: [rgb(0xf58fe6), rgb(0x8a3fa8)])!.draw(in: NSRect(x: 0, y: 0, width: 220, height: 62), angle: 90)
    fill(rgb(0x0c0613), NSRect(x: 0, y: 60, width: 220, height: 5))
    // three spotlights crossing on the star
    for (top, spread) in [(110.0, 62.0), (40.0, 40.0), (180.0, 40.0)] as [(CGFloat, CGFloat)] {
        rgb(0xffffff, 0.10).setFill()
        poly([(top - 10, 220), (top + 10, 220), (110 + spread, 30), (110 - spread, 30)]).fill()
    }
    // curtains: folds are bands of light and dark red
    mirrored {
        let curtain = NSBezierPath()
        curtain.move(to: NSPoint(x: 0, y: 220))
        curtain.line(to: NSPoint(x: 78, y: 220))
        curtain.curve(to: NSPoint(x: 26, y: 96), controlPoint1: NSPoint(x: 66, y: 170), controlPoint2: NSPoint(x: 44, y: 120))
        curtain.curve(to: NSPoint(x: 40, y: 0), controlPoint1: NSPoint(x: 26, y: 60), controlPoint2: NSPoint(x: 34, y: 30))
        curtain.line(to: NSPoint(x: 0, y: 0))
        curtain.close()
        NSGradient(colors: [rgb(0x8f1f1f), rgb(0xe35a54), rgb(0xa32626), rgb(0xe8655e), rgb(0x8a1c1c)])!.draw(in: curtain, angle: 0)
        fill(rgb(0xf7c948), NSRect(x: -6, y: 88, width: 40, height: 16), radius: 7)
        fill(rgb(0xffe08a), NSRect(x: -6, y: 98, width: 40, height: 4), radius: 2)
    }
    // lightning
    mirrored {
        rgb(0xffd84a).setFill()
        poly([(60, 196), (72, 196), (66, 180), (76, 180), (58, 152), (63, 172), (54, 172)]).fill()
    }
    // the star: arms first, so the body sits on top of the shoulders
    let skin = rgb(0x7a4fb5), skinLight = rgb(0x9a6fd6), skinDark = rgb(0x33214f)
    mirrored {
        let arm = NSBezierPath()
        arm.lineWidth = 25; arm.lineCapStyle = .round; arm.lineJoinStyle = .round
        arm.move(to: NSPoint(x: 74, y: 102)); arm.line(to: NSPoint(x: 37, y: 91)); arm.line(to: NSPoint(x: 43, y: 134))
        skin.setStroke(); arm.stroke()
        skinLight.setFill()
        NSBezierPath(ovalIn: NSRect(x: 30, y: 86, width: 40, height: 34)).fill()   // bicep
        NSBezierPath(ovalIn: NSRect(x: 27, y: 128, width: 32, height: 28)).fill()  // fist
        let knuckles = NSBezierPath()
        knuckles.lineWidth = 1.6; skinDark.withAlphaComponent(0.55).setStroke()
        for x in [36.0, 43.0, 50.0] as [CGFloat] { knuckles.move(to: NSPoint(x: x, y: 143)); knuckles.line(to: NSPoint(x: x, y: 151)) }
        knuckles.stroke()
        let shine = NSBezierPath()
        shine.lineWidth = 2.4; shine.lineCapStyle = .round; rgb(0xffffff, 0.5).setStroke()
        shine.move(to: NSPoint(x: 40, y: 111)); shine.curve(to: NSPoint(x: 58, y: 109), controlPoint1: NSPoint(x: 45, y: 117), controlPoint2: NSPoint(x: 54, y: 116))
        shine.stroke()
    }
    // body: a notch shape, wide at the shoulders
    let body = NSBezierPath()
    body.move(to: NSPoint(x: 56, y: 128))
    body.line(to: NSPoint(x: 164, y: 128))
    body.line(to: NSPoint(x: 153, y: 64))
    body.curve(to: NSPoint(x: 140, y: 50), controlPoint1: NSPoint(x: 152, y: 56), controlPoint2: NSPoint(x: 147, y: 50))
    body.line(to: NSPoint(x: 80, y: 50))
    body.curve(to: NSPoint(x: 67, y: 64), controlPoint1: NSPoint(x: 73, y: 50), controlPoint2: NSPoint(x: 68, y: 56))
    body.close()
    NSGradient(colors: [skin, skinDark])!.draw(in: body, angle: 90)
    // headband
    fill(rgb(0xe5484d), NSRect(x: 57, y: 112, width: 106, height: 11))
    fill(rgb(0xff7a7d), NSRect(x: 57, y: 120, width: 106, height: 3))
    // sunglasses
    fill(rgb(0x08080a), NSRect(x: 73, y: 86, width: 33, height: 20), radius: 7)
    fill(rgb(0x08080a), NSRect(x: 114, y: 86, width: 33, height: 20), radius: 7)
    fill(rgb(0x08080a), NSRect(x: 104, y: 97, width: 12, height: 4))
    rgb(0xffffff, 0.45).setStroke()
    for x in [80.0, 121.0] as [CGFloat] {
        let glint = NSBezierPath(); glint.lineWidth = 2.4; glint.lineCapStyle = .round
        glint.move(to: NSPoint(x: x, y: 91)); glint.line(to: NSPoint(x: x + 9, y: 101)); glint.stroke()
    }
    // smirk
    let smirk = NSBezierPath()
    smirk.lineWidth = 5; smirk.lineCapStyle = .round
    smirk.move(to: NSPoint(x: 92, y: 72)); smirk.curve(to: NSPoint(x: 133, y: 78), controlPoint1: NSPoint(x: 103, y: 59), controlPoint2: NSPoint(x: 125, y: 61))
    rgb(0xffffff, 0.95).setStroke(); smirk.stroke()
    // a dumbbell it just put down
    fill(rgb(0x2a2a30), NSRect(x: 150, y: 36, width: 36, height: 5), radius: 2)
    for x in [146.0, 180.0] as [CGFloat] { fill(rgb(0x15151a), NSRect(x: x, y: 28, width: 10, height: 21), radius: 3) }
    NSGraphicsContext.restoreGraphicsState()
}
let logo = frame(640, 250) {
    fill(wall, NSRect(x: 0, y: 0, width: 640, height: 250), radius: 28)
    NSGraphicsContext.saveGraphicsState()
    let place = NSAffineTransform()
    place.translateX(by: 34, yBy: 15)
    place.concat()
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    let tx: CGFloat = 292
    text("Interesting", tx, 148, size: 46, weight: .black)
    text("Notch", tx, 98, size: 46, weight: .black, color: amber)
    text("Boring Notch, on steroids.", tx + 2, 68, size: 17, weight: .semibold, color: cream, italic: true)
    text("same notch. more muscle. worse attitude.", tx + 2, 46, size: 12, color: grey)
}
try! NSBitmapImageRep(cgImage: logo).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "media/logo.png"))

// 1. Idle: the Memoji cycles through moods when nothing is playing.
gif("idle", [("sleeping_face", "nothing playing, so it naps"), ("peekaboo", "peekaboo"), ("thinking_face", "deep thoughts"), ("face_with_starry_eyes", "excited about nothing"),
             ("face_with_rolling_eyes", "bored"), ("wink", "flirting with the menu bar"), ("person_meditating", "inner peace")].map { name, caption in
    (notch(left: 14, right: 50, caption: caption) { _, rx, y in face(name, rx + 8, y + 1) }, 1.1)
})

// 2. Typing: eyes look down at the laptop and dart left and right. Then the other reactions.
var typing: [(CGImage, Double)] = []
for _ in 0..<3 {
    for name in ["typing_c", "typing_l", "typing_c", "typing_r"] {
        typing.append((notch(left: 14, right: 60, caption: "you type, it watches your fingers") { _, rx, y in memoji(name).draw(in: NSRect(x: rx + 6, y: y + 1, width: 45, height: 34)) }, 0.28))
    }
}
for (name, caption) in [("surprise", "typing like a maniac"), ("exploding_head", "backspace, backspace, backspace"), ("sleeping_face", "two minutes idle. gone.")] {
    typing.append((notch(left: 14, right: 50, caption: caption) { _, rx, y in face(name, rx + 8, y + 1) }, 1.5))
}
gif("typing", typing)

// 3. Now Playing fix: macOS says nothing is playing while Spotify plays. Now it falls back to Spotify.
func music(_ bars: [CGFloat], caption: String) -> CGImage {
    notch(left: 50, right: 50, caption: caption) { lx, rx, y in
        fill(NSColor(red: 0.18, green: 0.36, blue: 0.34, alpha: 1), NSRect(x: lx + 11, y: y + 5, width: 26, height: 26), radius: 6)
        text("♪", lx + 18, y + 9, size: 14, weight: .bold, color: NSColor(red: 0.62, green: 0.88, blue: 0.8, alpha: 1))
        for (i, h) in bars.enumerated() { fill(cream, NSRect(x: rx + 12 + CGFloat(i) * 6, y: y + 18 - h / 2, width: 3, height: h), radius: 1.5) }
    }
}
var playing: [(CGImage, Double)] = [
    (notch(left: 14, right: 50, caption: "before: Spotify is playing. macOS: \"nothing is playing\"") { _, rx, y in face("person_shrugging", rx + 8, y + 1) }, 2.4),
    (notch(left: 14, right: 50, caption: "so the notch showed nothing. for a music app. great.") { _, rx, y in face("person_face_palm", rx + 8, y + 1) }, 2.0),
]
for bars in [[8, 16, 10, 20, 12], [16, 8, 20, 10, 18], [10, 20, 8, 16, 10], [20, 12, 16, 8, 16], [8, 16, 10, 20, 12], [16, 8, 20, 10, 18]] as [[CGFloat]] {
    playing.append((music(bars, caption: "after: no answer from macOS? ask Spotify directly"), 0.4))
}
gif("now-playing", playing)

// 4. Meeting countdown: the bar drains and the Memoji gets more worried.
let stages: [(String, String, CGFloat, NSColor, String)] = [
    ("smirk", "15m", 1.0, .systemGreen, "15 minutes out. relaxed."), ("thinking_face", "8m", 0.53, .systemYellow, "8 minutes. did you prepare anything?"),
    ("grinning_face_with_sweat", "4m", 0.27, .systemOrange, "4 minutes. no, you did not."), ("face_screaming_in_fear", "1m", 0.07, .systemRed, "1 minute. panic."),
    ("person_waving", "NOW", 0, .systemRed, "go. go go go."),
]
func countdown(_ faceName: String, _ label: String, _ fraction: CGFloat, _ color: NSColor, caption: String, skip: Bool = false) -> CGImage {
    notch(left: 56, right: 56, caption: caption) { lx, rx, y in
        face(faceName, lx + 11, y + 1)
        if skip {
            text(label, rx + 8, y + 11, size: 11, weight: .bold, color: color)
            fill(NSColor(white: 1, alpha: 0.24), NSRect(x: rx + 30, y: y + 9, width: 18, height: 18), radius: 9)
            text("✕", rx + 34.5, y + 11.5, size: 9, weight: .bold)
        } else {
            text(label, rx + 28 - width(label, size: 11, weight: .bold) / 2, y + 17, size: 11, weight: .bold, color: color)
            fill(NSColor(white: 1, alpha: 0.18), NSRect(x: rx + 8, y: y + 9, width: 40, height: 4), radius: 2)
            if fraction > 0 { fill(color, NSRect(x: rx + 8, y: y + 9, width: 40 * fraction, height: 4), radius: 2) }
        }
    }
}
gif("countdown", stages.map { (countdown($0.0, $0.1, $0.2, $0.3, caption: $0.4), 1.3) })

// 5. Skip a meeting: hover, click the x, celebrate.
gif("skip", [
    (countdown("grinning_face_with_sweat", "4m", 0.27, .systemOrange, caption: "meeting got cancelled on a call?"), 1.6),
    (countdown("grinning_face_with_sweat", "4m", 0.27, .systemOrange, caption: "hover the timer, a skip button appears", skip: true), 1.8),
    (banner("face_with_party_horn", "Meeting cancel! Jolly, Bala", caption: "click. freedom."), 2.2),
    (empty, 0.5),
])

// 6. Roasts, battery drama and the pet, as banners.
var roasts: [(CGImage, Double)] = []
for (faceName, line, caption) in [
    ("one_raised_eyebrow", "Vela paaru da, Bala", "10 minutes in WhatsApp"), ("yawn", "Thoongu da, Bala", "still working at 2 AM"),
    ("smirk", "Ellam AI kitta ye kekkura, Bala", "30 minutes of asking an AI everything"), ("grinning_face_with_sweat", "Charger enga da, Bala?", "battery at 20%"),
    ("dizzy_birds", "Saaga poren, Bala. Charger!", "battery at 5%"), ("pouting_face", "Pasikudhu, Bala. Break edu", "the pet is hungry: you have not taken a break"),
    ("person_with_tissue", "Thanni kudi da, Bala", "the pet is thirsty: drink water"),
] {
    roasts.append((banner(faceName, line, caption: caption), 1.9))
    roasts.append((empty, 0.3))
}
gif("roast", roasts)

// 7. Next-up card: the Memoji waves, ducks and comes back with a new face and a new line.
let cardW: CGFloat = 320, cardH: CGFloat = 150
func card(_ faceName: String?, rise: CGFloat, line: String) -> CGImage {
    frame(cardW, cardH) {
        let rect = NSRect(x: 0, y: 0, width: cardW, height: cardH)
        fill(NSColor(white: 0.09, alpha: 1), rect, radius: 16)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16).addClip()
        if let faceName { face(faceName, cardW - 98, -92 + 92 * rise, 92) }
        NSGraphicsContext.restoreGraphicsState()
        text("Next up · in 42m", 14, cardH - 28, size: 11, color: grey)
        text("+3 later", cardW - 84, cardH - 28, size: 11, color: NSColor(white: 0.85, alpha: 1))
        fill(NSColor(white: 1, alpha: 0.14), NSRect(x: cardW - 32, y: cardH - 31, width: 18, height: 18), radius: 9)
        text("✕", cardW - 27.5, cardH - 28.5, size: 9, weight: .bold, color: NSColor(white: 0.85, alpha: 1))
        text("Daily stand-up", 14, cardH - 53, size: 15, weight: .semibold)
        text(line, 14, cardH - 75, size: 11, color: cream, italic: true)
        // pet bars: energy and water
        text("⚡", 13, 30, size: 8, color: .systemYellow)
        fill(NSColor(white: 1, alpha: 0.15), NSRect(x: 25, y: 32, width: 26, height: 4), radius: 2)
        fill(.systemYellow, NSRect(x: 25, y: 32, width: 17, height: 4), radius: 2)
        text("💧", 58, 30, size: 7)
        fill(NSColor(white: 1, alpha: 0.15), NSRect(x: 71, y: 32, width: 26, height: 4), radius: 2)
        fill(.cyan, NSRect(x: 71, y: 32, width: 9, height: 4), radius: 2)
        text("11:30 – 12:00", 14, 11, size: 11, color: grey)
    }
}
let turns = [("thinking_face", "Kadhai ready ah, Bala?"), ("person_nervous", "Start looking busy, Bala"), ("face_with_rolling_eyes", "Vela paakara maari nadi, Bala"), ("crossed_fingers", "Oru commit aachum podu, Bala")]
var cards: [(CGImage, Double)] = []
for (i, turn) in turns.enumerated() {
    let next = turns[(i + 1) % turns.count]
    cards += [(card(turn.0, rise: 1, line: turn.1), 1.8), (card("person_waving", rise: 1, line: turn.1), 0.7), (card("person_waving", rise: 0.5, line: turn.1), 0.08),
              (card(nil, rise: 0, line: turn.1), 0.3), (card(next.0, rise: 0.5, line: next.1), 0.08), (card(next.0, rise: 1.06, line: next.1), 0.08)]
}
gif("next-up", cards)

// 8. Keep-awake: tap the sleeping Memoji and it stands guard, even on the lock screen.
func guardStrip(_ faceName: String, caption: String) -> CGImage {
    notch(left: 48, right: 84, caption: caption) { lx, rx, y in
        face(faceName, lx + 7, y + 1)
        text("☕ On guard", rx + 8, y + 11, size: 11, weight: .semibold, color: amber)
    }
}
gif("guard", [
    (notch(left: 14, right: 50, caption: "agents running overnight? tap the sleeping Memoji") { _, rx, y in face("sleeping_face", rx + 8, y + 1) }, 2.0),
    (banner("hands_on_hips", "Thoonga maaten, Bala. On guard", caption: "your Mac now stays awake, even when locked"), 2.0),
    (guardStrip("hands_on_hips", caption: "lock screen: it stands watch"), 1.4), (guardStrip("proud", caption: "lock screen: it stands watch"), 1.4),
    (guardStrip("one_raised_eyebrow", caption: "lock screen: it stands watch"), 1.4),
    (banner("thumbs_up", "Ellam safe, Bala. Naan paathukitten", caption: "you unlock. it reports in."), 2.2),
])

print("made \(try! FileManager.default.contentsOfDirectory(atPath: "media").filter { $0.hasSuffix(".gif") }.count) gifs and a logo")

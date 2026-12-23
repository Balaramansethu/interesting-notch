//  Dancer3D.swift
//  Shows the owner's Memoji as a full-body 3D dancer (MemojiDancer3D.m). It draws off the main thread and keeps
//  only the newest pose, so a slow frame is skipped instead of holding up the notch.
import AppKit
import os
import SwiftUI

@MainActor
final class Dancer3D: ObservableObject {
    static let shared = Dancer3D()

    enum State { case loading, ready, unavailable }
    /// While `loading` nothing is drawn; `unavailable` means the 2D dancer should be used.
    @Published private(set) var state = State.loading

    private let queue = DispatchQueue(label: "interestingnotch.dancer3d", qos: .userInitiated)  // the figure is only touched here
    private nonisolated(unsafe) var figure: MemojiDancer3D?
    private let screens = NSHashTable<DancerSurface>.weakObjects()  // one per display showing the notch
    private var drawing = false, lastStart = 0.0, lastPlayed = 0.0
    private var frames = 0, spent = 0.0, slowest = 0.0, lastLog = 0.0

    private init() {
        guard !UserDefaults.standard.bool(forKey: "dancer2D") else { state = .unavailable; return }  // -dancer2D YES: keep the drawn dancer
        queue.async {
            do {
                let made = try MemojiDancer3D(memoji: MemojiDancer3D.memojiOnThisMac(), pockets: 0, onBlack: true, happy: true)
                self.figure = made
                DispatchQueue.main.async { self.state = .ready }
                os_log("%{public}@", "Dancer3D ready")
            } catch {
                os_log("%{public}@", "Dancer3D unavailable, using the 2D dancer: \(error.localizedDescription)")
                DispatchQueue.main.async { self.state = .unavailable }
            }
        }
        // Never leave the space empty: if building the figure hangs, the 2D dancer steps in until it is done.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if self.state == .loading { self.state = .unavailable } }
    }

    fileprivate func add(_ surface: DancerSurface) { screens.add(surface) }

    /// Called by each surface at 30 frames a second. With two displays the second call in a frame does nothing.
    fileprivate func step(size: CGSize, scale: CGFloat) {
        let now = ProcessInfo.processInfo.systemUptime, playing = MusicManager.shared.isPlaying
        guard state == .ready, !drawing, now - lastStart > (playing || now - lastPlayed < 2 ? 0.02 : 0.1), size.width > 0, size.height > 0 else { return }  // paused: ten a second is plenty for breathing
        if playing { lastPlayed = now }
        let pose = Choreographer.shared.pose(at: now, playing: playing)
        drawing = true
        lastStart = now
        let numbers = MDDancePose(pose), w = Int32(size.width * scale * 1.5), h = Int32(size.height * scale * 1.5)  // drawn larger, then shrunk: smoother edges
        queue.async {
            let picture = autoreleasepool { () -> CGImage? in
                self.figure?.dance(numbers)
                return self.figure?.newFrame(withWidth: w, height: h)
            }
            let took = ProcessInfo.processInfo.systemUptime - now
            DispatchQueue.main.async {
                self.drawing = false
                guard let picture else {
                    os_log("%{public}@", "Dancer3D stopped drawing, using the 2D dancer")
                    self.state = .unavailable
                    return
                }
                self.screens.allObjects.forEach { $0.show(picture) }
                self.note(took)
            }
        }
    }

    private func note(_ took: Double) {
        guard UserDefaults.standard.bool(forKey: "debugBrain") else { return }
        frames += 1; spent += took; slowest = max(slowest, took)
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastLog > 5 else { return }
        if lastLog > 0 { os_log("%{public}@", String(format: "Dancer3D %.0f frames/s, %.1f ms each, slowest %.1f", Double(frames) / (now - lastLog), spent / Double(frames) * 1000, slowest * 1000)) }
        frames = 0; spent = 0; slowest = 0; lastLog = now
    }
}

/// Shows the frames. It runs its own clock, so SwiftUI does not lay the notch out again for every frame.
final class DancerSurface: NSView {
    private var clock: CADisplayLink?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        layer?.minificationFilter = .trilinear
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidMoveToWindow() {
        clock?.invalidate()  // also lets go of this view, which the clock holds on to
        clock = nil
        guard window != nil else { return }
        clock = displayLink(target: self, selector: #selector(tick))
        clock?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        clock?.add(to: .main, forMode: .common)
    }

    @objc private func tick() { Dancer3D.shared.step(size: bounds.size, scale: window?.backingScaleFactor ?? 2) }

    func show(_ picture: CGImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)  // no cross-fade between frames
        layer?.contents = picture
        CATransaction.commit()
    }
}

struct Dancer3DView: NSViewRepresentable {
    func makeNSView(context: Context) -> DancerSurface {
        let surface = DancerSurface()
        Dancer3D.shared.add(surface)
        return surface
    }
    func updateNSView(_ surface: DancerSurface, context: Context) {}
}

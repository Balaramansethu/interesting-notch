//
//  AnimatedFace.swift
//
// Created by Harsh Vardhan  Goswami  on  04/08/24.
//

import SwiftUI
import os

// Custom build: the idle face is the owner's Memoji, cycling through moods.
struct MinimalFaceFeatures: View {
    enum Motion { case breathe, bounce, tilt, wiggle, still }

    // (asset name, how it moves, seconds per swing)
    private static let moods: [(String, Motion, Double)] = [
        ("memoji_sleeping_face", .breathe, 2.2),
        ("memoji_peekaboo", .bounce, 1.2),
        ("memoji_thinking_face", .tilt, 1.8),
        ("memoji_face_with_starry_eyes", .bounce, 0.35),
        ("memoji_face_with_rolling_eyes", .tilt, 2.5),
        ("memoji_yawn", .breathe, 1.6),
        ("memoji_wink", .wiggle, 0.6),
        ("memoji_technologist", .breathe, 1.4),
        ("memoji_person_waving", .wiggle, 0.4),
        ("memoji_smirk", .tilt, 2.0),
        ("memoji_head_in_clouds", .breathe, 2.4),
        ("memoji_person_meditating", .breathe, 2.8),
        ("memoji_face_with_party_horn", .bounce, 0.3),
    ]
    private static let secondsPerMood: UInt64 = 8

    @State private var index = Int.random(in: 0..<MinimalFaceFeatures.moods.count)
    @State private var shown = ""        // what is on screen: an asset name, or "typing"
    @State private var hidden = false    // ducked below the notch while the picture is swapped
    @State private var swing = false     // drives the gentle motion
    @State private var motion = Motion.breathe
    @State private var typingFrame = 0
    private static let typingFrames = ["memoji_typing_c", "memoji_typing_l", "memoji_typing_c", "memoji_typing_r"]
    @ObservedObject private var brain = MemojiBrain.shared  // typing, battery and pet reactions
    var height: CGFloat = 28
    var width: CGFloat = 34

    init(height: CGFloat = 28, width: CGFloat = 34) {
        self.height = height
        self.width = width
    }

    /// What should be showing: a reaction if there is one, otherwise the current mood.
    private var target: String {
        guard let face = brain.face else { return Self.moods[index].0 }
        return face == "typing" ? "typing" : "memoji_" + face
    }

    var body: some View {
        // The picture is never torn down and rebuilt: it ducks, swaps while out of sight, and rises.
        Image(shown == "typing" ? Self.typingFrames[typingFrame % 4] : (shown.isEmpty ? Self.moods[index].0 : shown))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .scaleEffect(motion == .breathe && swing ? 1.06 : 1.0)
            .rotationEffect(.degrees(rotation))  // turns around its middle, so the head doesn't swing sideways under the notch
            .offset(y: motion == .bounce ? (swing ? -2 : 2) : 0)
            .offset(y: hidden ? height + 6 : 0)  // its own modifier, so ducking never fights the motion above
            .frame(width: width, height: height)
            .clipped()
            .task(id: target) { await show(target) }
            .task(id: shown == "typing") {
                // Typing: three repainted frames of the laptop pose, eyes down and darting left and right.
                while shown == "typing" && !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 280_000_000)
                    typingFrame += 1
                }
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: Self.secondsPerMood * 1_000_000_000)
                    var next = Int.random(in: 0..<Self.moods.count - 1)
                    if next >= index { next += 1 }  // never the same mood twice in a row
                    index = next
                }
            }
    }

    private var rotation: Double {
        switch motion {
        case .tilt: return swing ? 4 : -2
        case .wiggle: return swing ? 4 : -4
        default: return 0
        }
    }

    /// How a picture moves and how long one swing takes.
    private static func movement(for name: String) -> (Motion, Double) {
        if name == "typing" { return (.still, 1) }  // only the eyes move
        if let mood = moods.first(where: { $0.0 == name }) { return (mood.1, mood.2) }
        return name == "memoji_surprise" ? (.bounce, 0.25) : (.breathe, 1.6)  // other reactions
    }

    private func show(_ next: String) async {
        let (nextMotion, period) = Self.movement(for: next)
        var instant = Transaction()
        instant.disablesAnimations = true
        if shown.isEmpty {  // first appearance: nothing to duck away from
            withTransaction(instant) { shown = next; motion = nextMotion }
        } else if shown == next {  // changed its mind mid-duck: just come back up
            if hidden { withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) { hidden = false } }
            return
        } else {
            withAnimation(.easeIn(duration: 0.16)) { hidden = true }
            try? await Task.sleep(nanoseconds: 170_000_000)
            if Task.isCancelled { return }  // a newer picture is on its way; it finishes the move
            withTransaction(instant) { shown = next; motion = nextMotion; swing = false }  // out of sight, so no snap is visible
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) { hidden = false }
        }
        if nextMotion != .still {
            withAnimation(.easeInOut(duration: period).repeatForever(autoreverses: true)) { swing = true }
        }
    }
}

struct Eye: View {
    @Binding var isBlinking: Bool
    
    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color.white)
            .frame(width: 4, height: isBlinking ? 1 : 4)
            .frame(maxWidth: 15, maxHeight: 15) // Adjusted max size
            .animation(.easeInOut(duration: 0.1), value: isBlinking)
    }
}

struct MinimalFaceFeatures_Previews: PreviewProvider {
    static var previews: some View {
        ZStack {
            Color.black
            MinimalFaceFeatures()
        }
        .previewLayout(.fixed(width: 60, height: 60)) // Adjusted preview size for better visibility
    }
}

// MARK: - Custom build: meeting countdown (last 15 minutes before a calendar event)

@MainActor
final class MeetingCountdown: ObservableObject {
    static let shared = MeetingCountdown()
    static let window: TimeInterval = 15 * 60

    @Published var next: EventModel?
    /// Meetings you skipped today, by `key`. Notch only: the calendar itself is not changed.
    @Published private(set) var skipped: Set<String> = []
    /// True while the mouse is on the countdown's skip button, so hovering there doesn't open the notch.
    var hoveringSkip = false
    private var skippedDay = Calendar.current.startOfDay(for: Date())

    /// Recurring meetings share an id, so the start time is part of the key.
    static func key(_ event: EventModel) -> String { "\(event.id)|\(Int(event.start.timeIntervalSince1970))" }

    func isSkipped(_ event: EventModel) -> Bool { skipped.contains(Self.key(event)) }

    func skip(_ event: EventModel) {
        skipped.insert(Self.key(event))
        hoveringSkip = false
        if next == event { next = nil }
        MemojiBrain.shared.say(Roast(face: "face_with_party_horn", line: ["Meeting cancel! Jolly, Bala", "Escape aayitta, Bala", "Oru meeting kammi, Bala"].randomElement()!))
        Task { await refresh() }
    }

    func restore(_ event: EventModel) {
        skipped.remove(Self.key(event))
        Task { await refresh() }
    }
    private var poller: Task<Void, Never>?

    /// Preview without a real meeting: launch with `-demoMeetingSeconds 200`.
    private let demo: EventModel? = {
        let seconds = UserDefaults.standard.double(forKey: "demoMeetingSeconds")
        guard seconds > 0 else { return nil }
        let start = Date().addingTimeInterval(seconds)
        return EventModel(
            id: "demo", start: start, end: start.addingTimeInterval(1800), title: "Demo meeting",
            location: nil, notes: nil, url: nil, isAllDay: false, type: .event(.accepted),
            calendar: CalendarModel(id: "demo", account: "", title: "", color: .systemBlue, isSubscribed: false, isReminder: false),
            participants: [], timeZone: nil, hasRecurrenceRules: false, priority: nil)
    }()

    private init() {
        poller = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: 20 * 1_000_000_000)
            }
        }
    }

    private func refresh() async {
        let calendar = CalendarManager.shared
        if calendar.calendarAuthorizationStatus == .notDetermined { await calendar.checkCalendarAuthorization() }
        let today = Calendar.current.startOfDay(for: Date())
        if today != skippedDay { skippedDay = today; skipped = [] }  // skips last one day
        var found = await calendar.nextMeeting(within: Self.window, skipping: { self.isSkipped($0) })
        if found == nil, let demo, !isSkipped(demo), demo.start > Date().addingTimeInterval(-60) { found = demo }
        if found != next { next = found }
    }

    /// Memoji mood, bar colour and swing speed for the time left.
    static func stage(secondsLeft: TimeInterval) -> (image: String, color: Color, period: Double) {
        switch secondsLeft {
        case 600...: return ("memoji_smirk", .green, 2.0)
        case 300..<600: return ("memoji_thinking_face", .yellow, 1.5)
        case 120..<300: return ("memoji_grinning_face_with_sweat", .orange, 0.8)
        case 0..<120: return ("memoji_face_screaming_in_fear", .red, 0.25)
        default: return ("memoji_person_waving", .red, 0.4)
        }
    }

    static func label(secondsLeft: TimeInterval) -> String {
        if secondsLeft <= 0 { return "NOW" }
        if secondsLeft < 60 { return "\(Int(secondsLeft))s" }
        return "\(Int((secondsLeft / 60).rounded(.up)))m"
    }
}

struct MeetingCountdownView: View {
    static let earWidth: CGFloat = 52
    private static let barWidth: CGFloat = 40

    let event: EventModel
    let notchWidth: CGFloat
    let height: CGFloat
    @State private var hovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = event.start.timeIntervalSince(context.date)
            let fraction = max(0, min(1, left / MeetingCountdown.window))
            let stage = MeetingCountdown.stage(secondsLeft: left)
            HStack(spacing: 0) {
                BobbingMemoji(name: stage.image, period: stage.period)
                    .frame(width: Self.earWidth, height: height)
                Rectangle().fill(.black).frame(width: notchWidth)
                let time = Text(MeetingCountdown.label(secondsLeft: left))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(stage.color)
                Group {
                    if hovering {
                        // Hover: the bar gives way to a skip button.
                        HStack(spacing: 5) {
                            time
                            Button { MeetingCountdown.shared.skip(event) } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(Color.white.opacity(0.22)))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Skip this meeting")
                        }
                    } else {
                        VStack(spacing: 3) {
                            time
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.18))
                                Capsule().fill(stage.color).frame(width: Self.barWidth * fraction)
                            }
                            .frame(width: Self.barWidth, height: 4)
                            .animation(.linear(duration: 1), value: fraction)
                        }
                    }
                }
                .frame(width: Self.earWidth, height: height)
                .contentShape(Rectangle())
                .onHover { inside in
                    hovering = inside
                    MeetingCountdown.shared.hoveringSkip = inside
                }
            }
            .frame(height: height)
            .help(event.title)
        }
    }
}

private struct BobbingMemoji: View {
    let name: String
    let period: Double
    @State private var swing = false

    var body: some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .offset(y: swing ? -1.5 : 1.5)
            .rotationEffect(.degrees(swing ? 5 : -5), anchor: .bottom)
            .id(name)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .clipped()
            .task(id: name) {
                swing = false
                withAnimation(.easeInOut(duration: period).repeatForever(autoreverses: true)) { swing = true }
            }
    }
}

// MARK: - Custom build: Memoji brain (typing reactions, battery drama, app roasts, pet)

struct Roast: Equatable {
    let face: String
    let line: String
}

@MainActor
final class MemojiBrain: ObservableObject {
    static let shared = MemojiBrain()

    /// Reaction face for the idle Memoji; nil = its normal mood cycle.
    @Published private(set) var face: String?
    /// Short banner beside the closed notch; clears itself.
    @Published private(set) var banner: Roast?
    /// Pet needs, 0 (empty) to 1 (full). Saved between launches.
    @Published private(set) var energy: Double
    @Published private(set) var water: Double

    private var lastKeys = CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
    private var typingRate = 0.0   // keys per second, smoothed
    private var sustainedRate = 0.0  // the same over a longer stretch, so one burst doesn't count as hammering
    private var faceSince = Date.distantPast
    private var deleteScore = 0.0  // rises while backspace is down
    private var frontApp = ""
    private var frontSince = Date()
    private var wasOnBreak = false
    private var lastBattery: Float = -1
    private var lastFired: [String: Date] = [:]
    private var lastBanner = Date.distantPast
    private var ticks = 0
    private var loop: Task<Void, Never>?

    private init() {
        let saved = UserDefaults.standard
        energy = saved.object(forKey: "petEnergy") as? Double ?? 1
        water = saved.object(forKey: "petWater") as? Double ?? 1
        loop = Task { [weak self] in
            if UserDefaults.standard.bool(forKey: "demoRoast") { await self?.demo() }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                self?.tick()
            }
        }
    }

    /// Show a line right away (used by keep-awake).
    func say(_ roast: Roast) {
        show("say", roast, cooldown: 0, force: true)
    }

    func drinkWater() {
        water = 1
        show("pet-thanks", Roast(face: "thumbs_up", line: "Nalla paiyan, Bala. Hydrated"), cooldown: 0, force: true)
    }

    // MARK: Lines

    private static let distraction = ["net.whatsapp", "ru.keepcoder.Telegram", "com.hnc.Discord", "com.netflix", "com.valvesoftware", "com.apple.TV", "tv.twitch", "com.burbn.instagram", "com.spotify.client"]
    private static let chat = ["com.tinyspeck.slackmacgap", "com.microsoft.teams"]
    private static let code = ["com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode", "com.apple.dt.Xcode", "com.todesktop", "dev.warp"]
    private static let browser = ["com.google.Chrome", "com.apple.Safari", "company.thebrowser", "org.mozilla.firefox", "com.brave.Browser", "com.microsoft.edgemac"]
    private static let ai = ["com.anthropic", "com.openai"]

    /// (key, minutes before it fires, minutes before it can fire again, face, lines)
    private static let appRoasts: [(apps: [String], key: String, after: Double, again: Double, faces: [String], lines: [String])] = [
        (distraction, "distraction", 10, 15, ["one_raised_eyebrow", "annoyed", "hands_on_hips", "person_face_palm"],
         ["Vela paaru da, Bala", "Podhum da, Bala. Podhum", "Innum evlo neram, Bala?", "Idhu dhaan un vela ah, Bala?", "Manager paatha enna aagum, Bala?", "Close pannu da, Bala", "Productivity poche, Bala"]),
        (chat, "chat", 20, 20, ["person_gossiping", "talk_to_the_hand", "face_with_rolling_eyes"],
         ["Chat podhum, vela paaru Bala", "Gossip ah, Bala?", "Reply pannitte iruka, Bala", "Status update ku 20 nimisham ah?"]),
        (browser, "browser", 30, 30, ["thinking_face", "one_raised_eyebrow", "smirk"],
         ["Research ah, time pass ah, Bala?", "Ethana tab open la irukku, Bala?", "Stack Overflow ah, YouTube ah?", "Browsing podhum, Bala"]),
        (ai, "ai", 30, 30, ["smirk", "person_shrugging", "wink"],
         ["Ellam AI kitta ye kekkura, Bala", "Nee dhaan engineer ah, Bala?", "Sondha moolai use pannu, Bala"]),
        (code, "code", 60, 45, ["proud", "technologist", "folded_hands"],
         ["1 hour ah code-u. Break edu, Bala", "Semma focus, Bala. Thanni kudi", "Kai valikkudha, Bala? Rest edu"]),
    ]
    private static let lateNight = ["Thoongu da, Bala", "Mani enna theriyuma, Bala?", "Naalaikku meeting irukku, thoongu", "Laptop ah moodu da, Bala", "Kannu sevandhu pochu, Bala"]

    // MARK: Loop

    private func tick() {
        ticks += 1
        let any = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)

        // Typing: backspace is polled four times a second, key rate once a second.
        let deleting = CGEventSource.keyState(.combinedSessionState, key: 51)
        deleteScore = max(0, min(12, deleteScore + (deleting ? 1 : -0.5)))
        if ticks % 4 == 0 {
            let keys = CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
            typingRate = typingRate * 0.5 + Double(keys &- lastKeys) * 0.5
            sustainedRate = sustainedRate * 0.85 + Double(keys &- lastKeys) * 0.15
            lastKeys = keys
            if UserDefaults.standard.bool(forKey: "debugBrain") { os_log("%{public}@", "MemojiBrain keys=\(keys) rate=\(String(format: "%.1f", typingRate)) idle=\(Int(idle)) delete=\(deleteScore) face=\(face ?? "nil") front=\(frontApp)") }
            everySecond(idle: idle)
        }

        let battery = BatteryStatusViewModel.shared
        let unplugged = !battery.isPluggedIn && battery.levelBattery > 0
        let reaction = Self.reaction(
            typingRate: typingRate, sustainedRate: sustainedRate, deleteScore: deleteScore, idle: idle,
            battery: unplugged ? Double(battery.levelBattery) : 100, petLow: min(energy, water) < 0.2, current: face)
        if reaction != face {
            // Changes among "nothing", "typing" and "shocked" wait until the current face has had 4 seconds,
            // so it settles instead of flickering. Anything more urgent (battery, backspace, sleep) shows at once.
            let calm: Set<String?> = [nil, "typing", "surprise"]
            if !(calm.contains(face) && calm.contains(reaction)) || Date().timeIntervalSince(faceSince) >= 4 {
                face = reaction
                faceSince = Date()
            }
        }
    }

    /// Which face the idle Memoji should make right now, most urgent first.
    /// A reaction is easier to stay in than to start (`current` is the face showing now), so typing in bursts
    /// or pausing between words doesn't flip it back and forth.
    static func reaction(typingRate: Double, sustainedRate: Double, deleteScore: Double, idle: TimeInterval, battery: Double, petLow: Bool, current: String? = nil) -> String? {
        if battery <= 5 { return "dizzy_birds" }
        if deleteScore >= (current == "exploding_head" ? 2 : 6) { return "exploding_head" }
        if sustainedRate >= (current == "surprise" ? 4 : 6.5) { return "surprise" }  // hammering the keys for a while, not one burst
        if idle >= 120 { return "sleeping_face" }
        if battery <= 20 { return "grinning_face_with_sweat" }
        if petLow { return "pouting_face" }
        let wasTyping = current == "typing" || current == "surprise"
        if typingRate >= (wasTyping ? 0.3 : 1.5) { return "typing" }  // eyes on the keyboard
        return nil
    }

    private func everySecond(idle: TimeInterval) {
        let now = Date()
        let active = idle < 60
        KeepAwake.shared.checkBattery(level: BatteryStatusViewModel.shared.levelBattery, pluggedIn: BatteryStatusViewModel.shared.isPluggedIn)

        // Pet: working drains it, a break of 3+ minutes refills energy; water only refills by tapping.
        if active {
            energy = max(0, energy - 1 / (90 * 60))
            water = max(0, water - 1 / (120 * 60))
        } else if idle >= 180 {
            energy = min(1, energy + 1 / (10 * 60))
        }
        if ticks % 240 == 0 {
            UserDefaults.standard.set(energy, forKey: "petEnergy")
            UserDefaults.standard.set(water, forKey: "petWater")
        }
        if idle >= 180 { wasOnBreak = true }
        if wasOnBreak && idle < 5 {
            wasOnBreak = false
            frontSince = now
            show("welcome", Roast(face: "happy_person_raising_one_hand", line: "Welcome back, Bala. Fresh ah?"), cooldown: 30)
        }
        guard active else { return }

        if energy < 0.2 { show("pet-energy", Roast(face: "pouting_face", line: ["Break edu da, Bala", "Pasikudhu, Bala. Break edu", "Ezhundhu nada da, Bala"].randomElement()!), cooldown: 20) }
        if water < 0.2 { show("pet-water", Roast(face: "person_with_tissue", line: ["Thanni kudi da, Bala", "Thaagama irukku, Bala", "Water bottle enga, Bala?"].randomElement()!), cooldown: 20) }

        // Battery drama: fires when a level is crossed.
        let battery = BatteryStatusViewModel.shared
        let level = battery.levelBattery
        if lastBattery >= 0 {
            if !battery.isPluggedIn {
                if level <= 5 && lastBattery > 5 { show("bat5", Roast(face: "dizzy_birds", line: "Saaga poren, Bala. Charger!"), cooldown: 0, force: true) }
                else if level <= 20 && lastBattery > 20 { show("bat20", Roast(face: "grinning_face_with_sweat", line: "Charger enga da, Bala?"), cooldown: 0, force: true) }
            } else if level >= 100 && lastBattery < 100 {
                show("bat100", Roast(face: "face_with_starry_eyes", line: "Full charge, Bala. Vera level"), cooldown: 0, force: true)
            }
        }
        lastBattery = level

        // App roasts: how long the same app has stayed in front.
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        if app != frontApp { frontApp = app; frontSince = now }
        let minutes = now.timeIntervalSince(frontSince) / 60
        let hour = Calendar.current.component(.hour, from: now)
        if hour < 5 {
            show("late", Roast(face: ["yawn", "sleeping_face", "person_gesturing_no"].randomElement()!, line: Self.lateNight.randomElement()!), cooldown: 30)
        }
        for roast in Self.appRoasts where minutes >= roast.after && roast.apps.contains(where: { app.hasPrefix($0) }) {
            show(roast.key, Roast(face: roast.faces.randomElement()!, line: roast.lines.randomElement()!), cooldown: roast.again)
        }
    }

    /// Shows a banner for 7 seconds, unless this kind fired within `cooldown` minutes or another banner was up in the last 90 seconds.
    private func show(_ key: String, _ roast: Roast, cooldown: Double, force: Bool = false) {
        let now = Date()
        if let last = lastFired[key], now.timeIntervalSince(last) < cooldown * 60 { return }
        if !force && now.timeIntervalSince(lastBanner) < 90 { return }
        lastFired[key] = now
        lastBanner = now
        banner = roast
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            if self?.banner == roast { self?.banner = nil }
        }
    }

    /// Preview: launch with `-demoRoast YES` to see one banner of each kind.
    private func demo() async {
        let samples = [
            Roast(face: "one_raised_eyebrow", line: "Vela paaru da, Bala"),
            Roast(face: "grinning_face_with_sweat", line: "Charger enga da, Bala?"),
            Roast(face: "pouting_face", line: "Pasikudhu, Bala. Break edu"),
            Roast(face: "yawn", line: "Thoongu da, Bala"),
            Roast(face: "person_with_tissue", line: "Thanni kudi da, Bala"),
        ]
        try? await Task.sleep(nanoseconds: 6_000_000_000)
        for sample in samples {
            banner = sample
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            banner = nil
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
    }
}

/// Memoji on the left of the closed notch, its line on the right. Each side is only as wide as what it holds.
struct RoastBannerView: View {
    private static let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private static let maxTextWidth: CGFloat = 150

    let roast: Roast
    let notchWidth: CGFloat
    let height: CGFloat

    /// Width of the Memoji side and the text side. Long lines wrap onto two rows instead of growing wider.
    static func ears(for roast: Roast, height: CGFloat) -> (left: CGFloat, right: CGFloat) {
        let oneRow = ceil((roast.line as NSString).size(withAttributes: [.font: font]).width) + 6
        let text = oneRow <= maxTextWidth ? oneRow : min(maxTextWidth, ceil(oneRow / 2) + 16)
        return (height + 4, text + 14)
    }

    var body: some View {
        let ears = Self.ears(for: roast, height: height)
        HStack(spacing: 0) {
            BobbingMemoji(name: "memoji_" + roast.face, period: 0.5)
                .frame(width: ears.left, height: height)
            Rectangle().fill(.black).frame(width: notchWidth)
            Text(roast.line)
                .font(Font(Self.font))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.85)
                .padding(.leading, 6)
                .frame(width: ears.right, height: height, alignment: .leading)
        }
        .frame(height: height)
    }
}

// MARK: - Custom build: keep-awake with a Memoji guard

@MainActor
final class KeepAwake: ObservableObject {
    static let shared = KeepAwake()

    @Published private(set) var isOn = false
    @Published private(set) var locked = false
    /// Holds the system awake while set. Display may still sleep and the screen may lock.
    private var activity: NSObjectProtocol?
    private var watchers: [Task<Void, Never>] = []

    private init() {
        for (name, nowLocked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            watchers.append(Task { [weak self] in
                for await _ in DistributedNotificationCenter.default().notifications(named: NSNotification.Name(name)) {
                    self?.screenChanged(locked: nowLocked)
                }
            })
        }
        // Testing: launch with `-keepAwakeOn YES` to start guarding straight away.
        if UserDefaults.standard.bool(forKey: "keepAwakeOn") { Task { self.toggle() } }
    }

    func toggle() {
        set(!isOn, line: isOn ? "Seri, thoongalam, Bala" : "Thoonga maaten, Bala. On guard")
    }

    /// Unplugged and nearly empty: stop guarding so the battery isn't drained flat.
    func checkBattery(level: Float, pluggedIn: Bool) {
        if isOn && !pluggedIn && level > 0 && level <= 10 {
            set(false, line: "Battery kammi, Bala. Thoonga poren")
        }
    }

    private func set(_ on: Bool, line: String) {
        if on {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.idleSystemSleepDisabled, .suddenTerminationDisabled], reason: "Keep awake (Memoji guard)")
        } else if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        isOn = on
        MemojiBrain.shared.say(Roast(face: on ? "hands_on_hips" : "yawn", line: line))
    }

    private func screenChanged(locked nowLocked: Bool) {
        locked = nowLocked
        if !nowLocked && isOn {
            MemojiBrain.shared.say(Roast(face: "thumbs_up", line: "Ellam safe, Bala. Naan paathukitten"))
        }
    }
}

/// Header button: sleeping Memoji = off, amber "On guard" pill = keeping the Mac awake.
struct KeepAwakeButton: View {
    @ObservedObject private var keepAwake = KeepAwake.shared
    static let amber = Color(red: 0.96, green: 0.73, blue: 0.26)

    var body: some View {
        Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { keepAwake.toggle() } } label: {
            HStack(spacing: 5) {
                Image(keepAwake.isOn ? "memoji_hands_on_hips" : "memoji_sleeping_face")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                if keepAwake.isOn {
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 10))
                    Text("On guard").font(.system(size: 11, weight: .semibold, design: .rounded))
                }
            }
            .foregroundStyle(Self.amber)
            .padding(.horizontal, keepAwake.isOn ? 9 : 4)
            .frame(height: 26)
            .background(Capsule().fill(keepAwake.isOn ? Self.amber.opacity(0.2) : Color.clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(keepAwake.isOn ? "Keeping your Mac awake. Click to stop." : "Keep your Mac awake, even when locked")
    }
}

/// Lock screen, keep-awake on: the Memoji stands watch beside the notch.
struct GuardView: View {
    static func ears(height: CGFloat) -> (left: CGFloat, right: CGFloat) { (height + 14, 76) }
    private static let poses = ["hands_on_hips", "proud", "one_raised_eyebrow", "peekaboo", "smirk"]

    let notchWidth: CGFloat
    let height: CGFloat
    @State private var pose = 0
    @State private var looking = false

    var body: some View {
        let ears = Self.ears(height: height)
        HStack(spacing: 0) {
            Image("memoji_" + Self.poses[pose % Self.poses.count])
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .rotationEffect(.degrees(looking ? 4 : -4), anchor: .bottom)  // slow look left and right
                .padding(.vertical, 1)
                .frame(width: ears.left, height: height)  // wide poses (elbows out) must fit uncut
            Rectangle().fill(.black).frame(width: notchWidth)
            HStack(spacing: 4) {
                Image(systemName: "cup.and.saucer.fill").font(.system(size: 10))
                Text("On guard").font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1)
            }
            .foregroundStyle(KeepAwakeButton.amber)
            .frame(width: ears.right, height: height)
        }
        .frame(height: height)
        .task {
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) { looking = true }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                withAnimation(.smooth) { pose += 1 }  // change of guard every minute
            }
        }
    }
}

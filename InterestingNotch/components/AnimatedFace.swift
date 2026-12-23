//
//  AnimatedFace.swift
//
// Created by Harsh Vardhan  Goswami  on  04/08/24.
//

import Combine
import CoreAudio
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
        ("memoji_face_with_starry_eyes", .bounce, 0.6),
        ("memoji_face_with_rolling_eyes", .tilt, 2.5),
        ("memoji_yawn", .breathe, 1.6),
        ("memoji_wink", .wiggle, 0.6),
        ("memoji_technologist", .breathe, 1.4),
        ("memoji_person_waving", .wiggle, 0.6),
        ("memoji_smirk", .tilt, 2.0),
        ("memoji_head_in_clouds", .breathe, 2.4),
        ("memoji_person_meditating", .breathe, 2.8),
        ("memoji_face_with_party_horn", .bounce, 0.6),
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
        Memoji.image(shown == "typing" ? Self.typingFrames[typingFrame % 4] : (shown.isEmpty ? Self.moods[index].0 : shown))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .padding(.vertical, motion == .bounce ? 2 : 0)  // room to bounce, so the frame never slices the head
            .scaleEffect(motion == .breathe && swing ? 1.06 : 1.0)
            .rotationEffect(.degrees(rotation))  // turns around its middle, so the head doesn't swing sideways under the notch
            .offset(y: motion == .bounce ? (swing ? -2 : 2) : 0)
            .offset(y: hidden ? height + 6 : 0)  // its own modifier, so ducking never fights the motion above
            .frame(width: width, height: height)
            .clipped()
            .task(id: target) { await show(target) }
            .onAppear { Self.trace("appear") }
            .onDisappear { Self.trace("disappear") }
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
        return name == "memoji_surprise" ? (.bounce, 0.4) : (.breathe, 1.6)  // other reactions
    }

    static func trace(_ what: String) {
        if UserDefaults.standard.bool(forKey: "debugBrain") { os_log("%{public}@", "IdleFace \(what) playing=\(MusicManager.shared.isPlaying) idle=\(MusicManager.shared.isPlayerIdle)") }
    }

    private func show(_ next: String) async {
        Self.trace("show \(next) from \(shown) hidden=\(hidden)")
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
        MemojiBrain.shared.say(Roast(face: "face_with_party_horn", line: Quips.one(["Meeting cancelled! Party, {name}", "You escaped, {name}", "One less meeting, {name}"], ["Meeting cancel! Jolly, {name}", "Escape aayitta, {name}", "Oru meeting kammi, {name}"])))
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
        Memoji.image(name)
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
        show("pet-thanks", Roast(face: "thumbs_up", line: Quips.one("Good human, {name}. Hydrated", "Super, {name}. Thanni kudicha")), cooldown: 0, force: true)
    }

    // MARK: Lines

    private static let distraction = ["net.whatsapp", "ru.keepcoder.Telegram", "com.hnc.Discord", "com.netflix", "com.valvesoftware", "com.apple.TV", "tv.twitch", "com.burbn.instagram", "com.spotify.client"]
    private static let chat = ["com.tinyspeck.slackmacgap", "com.microsoft.teams"]
    private static let code = ["com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode", "com.apple.dt.Xcode", "com.todesktop", "dev.warp"]
    private static let browser = ["com.google.Chrome", "com.apple.Safari", "company.thebrowser", "org.mozilla.firefox", "com.brave.Browser", "com.microsoft.edgemac"]
    private static let ai = ["com.anthropic", "com.openai"]

    /// (key, minutes before it fires, minutes before it can fire again, faces, English lines, Thanglish lines)
    private static let appRoasts: [(apps: [String], key: String, after: Double, again: Double, faces: [String], english: [String], thanglish: [String])] = [
        (distraction, "distraction", 10, 15, ["one_raised_eyebrow", "annoyed", "hands_on_hips", "person_face_palm"],
         ["Get back to work, {name}", "Enough, {name}. Enough", "How much longer, {name}?", "Is this your job now, {name}?", "Your manager can smell this, {name}", "Close it, {name}. You know you should", "Productivity has left the building, {name}"],
         ["Vela paaru da, {name}", "Podhum da, {name}. Podhum", "Innum evlo neram, {name}?", "Idhu dhaan un vela ah, {name}?", "Manager paatha enna aagum, {name}?", "Close pannu da, {name}", "Productivity poche, {name}"]),
        (chat, "chat", 20, 20, ["person_gossiping", "talk_to_the_hand", "face_with_rolling_eyes"],
         ["Less chatting, more doing, {name}", "Is this gossip, {name}?", "Still replying, {name}?", "Twenty minutes for a status update, {name}?"],
         ["Chat podhum, vela paaru {name}", "Gossip ah, {name}?", "Reply pannitte iruka, {name}", "Status update ku 20 nimisham ah?"]),
        (browser, "browser", 30, 30, ["thinking_face", "one_raised_eyebrow", "smirk"],
         ["Research or procrastination, {name}?", "How many tabs is that, {name}?", "Stack Overflow or YouTube, {name}?", "Enough browsing, {name}"],
         ["Research ah, time pass ah, {name}?", "Ethana tab open la irukku, {name}?", "Stack Overflow ah, YouTube ah?", "Browsing podhum, {name}"]),
        (ai, "ai", 30, 30, ["smirk", "person_shrugging", "wink"],
         ["Asking the AI everything again, {name}?", "Are you the engineer or not, {name}?", "Use your own brain, {name}"],
         ["Ellam AI kitta ye kekkura, {name}", "Nee dhaan engineer ah, {name}?", "Sondha moolai use pannu, {name}"]),
        (code, "code", 60, 45, ["proud", "technologist", "folded_hands"],
         ["An hour of code. Take a break, {name}", "Great focus, {name}. Now drink water", "Hands hurting yet, {name}? Rest"],
         ["1 hour ah code-u. Break edu, {name}", "Semma focus, {name}. Thanni kudi", "Kai valikkudha, {name}? Rest edu"]),
    ]
    private static let lateNight = (
        english: ["Go to sleep, {name}", "Do you know what time it is, {name}?", "You have a meeting tomorrow. Sleep", "Close the laptop, {name}", "Your eyes are red, {name}"],
        thanglish: ["Thoongu da, {name}", "Mani enna theriyuma, {name}?", "Naalaikku meeting irukku, thoongu", "Laptop ah moodu da, {name}", "Kannu sevandhu pochu, {name}"])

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
            show("welcome", Roast(face: "happy_person_raising_one_hand", line: Quips.one("Welcome back, {name}. Refreshed?", "Welcome back, {name}. Fresh ah?")), cooldown: 30)
        }
        guard active else { return }

        if energy < 0.2 { show("pet-energy", Roast(face: "pouting_face", line: Quips.one(["Take a break, {name}", "I'm starving, {name}. Take a break", "Stand up and walk, {name}"], ["Break edu da, {name}", "Pasikudhu, {name}. Break edu", "Ezhundhu nada da, {name}"])), cooldown: 20) }
        if water < 0.2 { show("pet-water", Roast(face: "person_with_tissue", line: Quips.one(["Drink some water, {name}", "So thirsty, {name}", "Where's your water bottle, {name}?"], ["Thanni kudi da, {name}", "Thaagama irukku, {name}", "Water bottle enga, {name}?"])), cooldown: 20) }

        // Battery drama: fires when a level is crossed.
        let battery = BatteryStatusViewModel.shared
        let level = battery.levelBattery
        if lastBattery >= 0 {
            if !battery.isPluggedIn {
                if level <= 5 && lastBattery > 5 { show("bat5", Roast(face: "dizzy_birds", line: Quips.one("I'm dying, {name}. Charger!", "Saaga poren, {name}. Charger!")), cooldown: 0, force: true) }
                else if level <= 20 && lastBattery > 20 { show("bat20", Roast(face: "grinning_face_with_sweat", line: Quips.one("Where's the charger, {name}?", "Charger enga da, {name}?")), cooldown: 0, force: true) }
            } else if level >= 100 && lastBattery < 100 {
                show("bat100", Roast(face: "face_with_starry_eyes", line: Quips.one("Fully charged, {name}. Unstoppable", "Full charge, {name}. Vera level")), cooldown: 0, force: true)
            }
        }
        lastBattery = level

        // App roasts: how long the same app has stayed in front.
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        if app != frontApp { frontApp = app; frontSince = now }
        let minutes = now.timeIntervalSince(frontSince) / 60
        let hour = Calendar.current.component(.hour, from: now)
        if hour < 5 {
            show("late", Roast(face: ["yawn", "sleeping_face", "person_gesturing_no"].randomElement()!, line: Quips.one(Self.lateNight.english, Self.lateNight.thanglish)), cooldown: 30)
        }
        for roast in Self.appRoasts where minutes >= roast.after && roast.apps.contains(where: { app.hasPrefix($0) }) {
            show(roast.key, Roast(face: roast.faces.randomElement()!, line: Quips.one(roast.english, roast.thanglish)), cooldown: roast.again)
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
            Roast(face: "one_raised_eyebrow", line: Quips.one("Get back to work, {name}", "Vela paaru da, {name}")),
            Roast(face: "grinning_face_with_sweat", line: Quips.one("Where's the charger, {name}?", "Charger enga da, {name}?")),
            Roast(face: "pouting_face", line: Quips.one("I'm starving, {name}. Take a break", "Pasikudhu, {name}. Break edu")),
            Roast(face: "yawn", line: Quips.one("Go to sleep, {name}", "Thoongu da, {name}")),
            Roast(face: "person_with_tissue", line: Quips.one("Drink some water, {name}", "Thanni kudi da, {name}")),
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
        set(!isOn, line: isOn ? Quips.one("Fine, let's sleep, {name}", "Seri, thoongalam, {name}") : Quips.one("Not sleeping, {name}. On guard", "Thoonga maaten, {name}. On guard"))
    }

    /// Unplugged and nearly empty: stop guarding so the battery isn't drained flat.
    func checkBattery(level: Float, pluggedIn: Bool) {
        if isOn && !pluggedIn && level > 0 && level <= 10 {
            set(false, line: Quips.one("Battery's low, {name}. Going to sleep", "Battery kammi, {name}. Thoonga poren"))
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
            MemojiBrain.shared.say(Roast(face: "thumbs_up", line: Quips.one("All safe, {name}. I kept watch", "Ellam safe, {name}. Naan paathukitten")))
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
                Memoji.image(keepAwake.isOn ? "memoji_hands_on_hips" : "memoji_sleeping_face")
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
            Memoji.image("memoji_" + Self.poses[pose % Self.poses.count])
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

// MARK: - Custom build: who it talks to, how, and whose Memoji it shows

/// The lines the app says. Each is written twice, in English and in Thanglish, with `{name}` where the owner's name goes.
enum Quips {
    static var isSet: Bool { UserDefaults.standard.string(forKey: "quipStyle") != nil }
    static var style: String { UserDefaults.standard.string(forKey: "quipStyle") ?? "both" }
    static var name: String {
        let saved = UserDefaults.standard.string(forKey: "quipName") ?? ""
        return saved.isEmpty ? "boss" : saved
    }

    static func fill(_ line: String, count: Int = 0) -> String {
        line.replacingOccurrences(of: "{name}", with: name).replacingOccurrences(of: "{n}", with: String(count))
    }

    /// The lines for the chosen style. "Both" alternates the two languages.
    static func lines(_ english: [String], _ thanglish: [String], count: Int = 0) -> [String] {
        let pool: [String]
        switch style {
        case "english": pool = english
        case "thanglish": pool = thanglish
        default: pool = zip(english, thanglish).flatMap { [$0, $1] } + english.dropFirst(thanglish.count) + thanglish.dropFirst(english.count)
        }
        return pool.map { fill($0, count: count) }
    }

    static func one(_ english: [String], _ thanglish: [String]) -> String { lines(english, thanglish).randomElement() ?? "" }
    static func one(_ english: String, _ thanglish: String) -> String { one([english], [thanglish]) }
}

/// The Memoji pictures. The app ships with one set; at setup it can copy the owner's own sticker poses from this Mac.
@MainActor
enum Memoji {
    private static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Memoji", isDirectory: true)
    private static var cache: [String: NSImage] = [:]
    static var usingOwn: Bool { UserDefaults.standard.bool(forKey: "memojiOwn") }

    /// `asset` is a built-in picture name such as "memoji_wink".
    static func image(_ asset: String) -> Image {
        guard usingOwn else { return Image(asset) }
        var pose = String(asset.dropFirst("memoji_".count))
        if pose.hasPrefix("typing_") { pose = "technologist" }  // the repainted typing eyes only fit the built-in face
        if let picture = own(pose) ?? own("pleasant_neutral") ?? own("happy") { return Image(nsImage: picture) }
        return Image(asset)
    }

    private static var heads: [String: CGImage] = [:]

    /// The same picture as `image`, as a CGImage for drawing the dancer's head. Always the same object for the
    /// same name, because the drawing code analyses a head picture once and remembers it by identity.
    static func cgImage(_ asset: String) -> CGImage? {
        let key = (usingOwn ? "own:" : "") + asset
        if let hit = heads[key] { return hit }
        let picture = (usingOwn ? own(String(asset.dropFirst("memoji_".count))) : nil) ?? NSImage(named: asset)
        guard let made = picture?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        heads[key] = made
        return made
    }

    private static func own(_ pose: String) -> NSImage? {
        if let hit = cache[pose] { return hit }
        guard let picture = decoded(folder.appendingPathComponent(pose + ".png")) else { return nil }
        cache[pose] = picture
        return picture
    }

    /// Reads a sticker and draws it into a small ready-to-show bitmap. A picture handed to the screen straight
    /// from a file is only decoded when first drawn, which shows as a blank frame each time a new pose comes up.
    nonisolated private static func decoded(_ file: URL) -> NSImage? {
        guard let source = NSImage(contentsOf: file) else { return nil }
        let side = 240  // the largest it is shown is 80 points, so 240 pixels covers a 3x screen
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        let picture = NSImage(size: NSSize(width: side, height: side))
        picture.addRepresentation(rep)
        return picture
    }

    /// Gets every pose ready ahead of time, off the main thread, so none is decoded in the middle of an animation.
    static func warmUp() {
        guard usingOwn else { return }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        Task.detached(priority: .utility) {
            var ready: [String: NSImage] = [:]
            for file in files where file.pathExtension == "png" {
                if let picture = decoded(file) { ready[file.deletingPathExtension().lastPathComponent] = picture }
            }
            let done = ready
            await MainActor.run { cache.merge(done) { old, _ in old } }
        }
    }

    /// The owner's own Memoji stickers. macOS draws them the first time the Memoji sticker picker is opened.
    /// Their names start with an id; built-in characters such as "shark" don't. With several Memoji, the fullest set wins.
    static func ownStickerFiles() -> [URL] {
        guard let realHome = getpwuid(getuid())?.pointee.pw_dir else { return [] }  // not the sandbox's home
        let stickers = URL(fileURLWithPath: String(cString: realHome)).appendingPathComponent("Library/Application Support/Animoji/Stickers")
        let files = (try? FileManager.default.contentsOfDirectory(at: stickers, includingPropertiesForKeys: nil)) ?? []
        let mine = files.filter { $0.pathExtension == "png" && $0.lastPathComponent.range(of: "^[0-9A-F-]{36}_", options: .regularExpression) != nil }
        return Dictionary(grouping: mine) { String($0.lastPathComponent.prefix(36)) }.values.max { $0.count < $1.count } ?? []
    }

    /// Copies the owner's stickers into this app's own folder. Returns how many poses were copied.
    @discardableResult
    static func importOwn() -> Int {
        let files = ownStickerFiles()
        guard !files.isEmpty else { return 0 }
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var copied = 0
        for file in files {
            let base = file.deletingPathExtension().lastPathComponent
            guard let marker = base.range(of: "_[0-9a-f]{32}_", options: .regularExpression) else { continue }
            let pose = base[marker.upperBound...].replacingOccurrences(of: "-", with: "_")
            if (try? FileManager.default.copyItem(at: file, to: folder.appendingPathComponent(pose + ".png"))) != nil { copied += 1 }
        }
        cache = [:]
        heads = [:]
        if copied > 0 { UserDefaults.standard.set(true, forKey: "memojiOwn"); warmUp() }
        return copied
    }
}

/// First launch: one question that must be answered. It finds the name and the Memoji itself and only asks for a yes.
@MainActor
enum Setup {
    static func askIfNeeded() {
        if !Quips.isSet { ask() }
    }

    static func ask() {
        let saved = UserDefaults.standard
        let guess = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        let found = Memoji.ownStickerFiles().count

        let box = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 124))
        let label = NSTextField(labelWithString: "It will call you:")
        label.frame = NSRect(x: 0, y: 102, width: 360, height: 18)
        let nameField = NSTextField(string: saved.string(forKey: "quipName") ?? guess)
        nameField.placeholderString = "Your name"
        nameField.frame = NSRect(x: 0, y: 76, width: 360, height: 22)
        let useMine = NSButton(checkboxWithTitle: found > 0 ? "Use my own Memoji from this Mac (\(found) poses found)" : "No Memoji stickers found on this Mac yet", target: nil, action: nil)
        useMine.state = found > 0 ? .on : .off
        useMine.isEnabled = found > 0
        useMine.frame = NSRect(x: 0, y: 48, width: 360, height: 20)
        let hint = NSTextField(wrappingLabelWithString: found > 0
            ? "Ticking this lets the app copy your Memoji stickers into its own folder. Nothing leaves your Mac."
            : "Open the Memoji stickers in Messages once so macOS draws them, then run this setup again from Settings. Until then a built-in Memoji is used.")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.frame = NSRect(x: 0, y: 0, width: 360, height: 44)
        [label, nameField, useMine, hint].forEach(box.addSubview)

        let alert = NSAlert()
        alert.messageText = "Set up your notch"
        alert.informativeText = "Your Memoji will talk to you by name. Pick the language of its lines to continue."
        alert.accessoryView = box
        alert.addButton(withTitle: "English")
        alert.addButton(withTitle: "Thanglish")
        alert.addButton(withTitle: "Both")
        alert.window.initialFirstResponder = nameField
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()  // no Cancel button, so it cannot be dismissed without choosing

        saved.set(answer == .alertFirstButtonReturn ? "english" : answer == .alertSecondButtonReturn ? "thanglish" : "both", forKey: "quipStyle")
        saved.set(nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "quipName")
        saved.set(false, forKey: "memojiOwn")
        if useMine.state == .on { Memoji.importOwn() }  // turns it on and gets the pictures ready if any were copied
        MemojiBrain.shared.say(Roast(face: "person_waving", line: Quips.one("Hello, {name}. I live here now", "Vanakkam, {name}. Inime naan inga dhaan")))
    }
}

// MARK: - Custom build: a Memoji that dances to the music, on the real beat

// BEGIN beat-tracker
/// Finds the beat in a stream of loudness readings and keeps a steady beat clock running.
/// Pure logic, no audio code, so it can be tested with a made-up drum track.
struct BeatTracker {
    private(set) var period = 0.5      // seconds per beat (starts at 120 BPM until the music says otherwise)
    private(set) var level = 0.0       // how loud it is right now, 0...1, smoothed
    private(set) var locked = false    // true once a tempo has been measured from real hits
    private var beats = 0.0            // the clock: whole numbers are beats
    private var pending = 0.0          // correction still to be eased in, in beats
    private var lastTime: Double?
    private var average = 0.0, previous = 0.0, lastHit = -10.0
    private var gaps: [Double] = []
    private var offBeatHits = 0

    /// One block of audio. `bass` is the energy of the low end, `loud` the overall loudness, `t` a clock in seconds.
    mutating func feed(bass: Double, loud: Double, at t: Double) {
        level += (min(1, loud * 5) - level) * 0.08
        let isHit = bass > average * 1.7 + 1e-7 && bass > previous && t - lastHit > 0.24 && loud > 0.004
        average += (bass - average) * 0.03
        previous = bass
        guard isHit else { return }

        var gap = t - lastHit
        lastHit = t
        if gap < 2 {
            while gap < 0.36 { gap *= 2 }     // fold into 83-166 beats a minute, where most music sits
            while gap >= 0.72 { gap /= 2 }
            gaps.append(gap)
            if gaps.count > 16 { gaps.removeFirst() }
            if gaps.count >= 4 {
                period += (gaps.sorted()[gaps.count / 2] - period) * 0.25
                locked = true
            }
        }
        // Ease the clock so that a beat lands on this hit.
        advance(to: t)
        let off = beats - beats.rounded()     // -0.5...0.5: how far this hit is from the nearest beat
        if abs(off) < 0.25 {
            pending -= off * 0.5
            offBeatHits = 0
        } else {
            offBeatHits += 1                  // hits keep landing between beats: the clock is half a beat out
            if offBeatHits >= 4 { pending -= off; offBeatHits = 0 }
        }
    }

    /// The beat clock at time `t`. It only ever moves forward, so motion driven by it never jumps back.
    mutating func beat(at t: Double) -> Double {
        advance(to: t)
        return beats
    }

    private mutating func advance(to t: Double) {
        guard let last = lastTime else { lastTime = t; return }
        let dt = max(0, min(0.25, t - last))
        lastTime = t
        let step = dt / period
        let ease = max(pending * min(1, dt / 0.15), -0.6 * step)  // slow down at most, never run backwards
        pending -= ease
        beats += step + ease
    }
}
// END beat-tracker

/// Listens to what the Mac is playing and feeds the beat tracker. macOS asks once for "System Audio Recording".
/// Only loudness numbers are worked out from the sound; nothing is stored or sent anywhere.
final class BeatListener: @unchecked Sendable {
    static let shared = BeatListener()

    private var lock = os_unfair_lock()
    private var tracker = BeatTracker()
    private var hearing = false
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private var lowPass: Float = 0
    private let queue = DispatchQueue(label: "interestingnotch.beat", qos: .userInteractive)      // audio arrives here
    private let setup = DispatchQueue(label: "interestingnotch.beat.setup", qos: .utility)     // starting and stopping: may wait on the permission prompt

    /// The beat clock, loudness (0...1), whether a tempo was found, and whether any sound is arriving.
    func now(at t: Double) -> (beat: Double, level: Double, locked: Bool, hearing: Bool, bpm: Double) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return (tracker.beat(at: t), tracker.level, tracker.locked, hearing, 60 / tracker.period)
    }

    func start() { setup.async { self.open() } }
    func stop() { setup.async { self.close() } }

    private func open() {
        guard proc == nil else { return }
        guard #available(macOS 14.2, *) else { return }  // older macOS cannot listen: the dance keeps a steady groove
        func note(_ step: String, _ status: OSStatus) {
            if UserDefaults.standard.bool(forKey: "debugBrain") { os_log("%{public}@", "BeatListener \(step): \(status)") }
        }
        // A tap on everything the Mac plays, left audible as normal.
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        var status = AudioHardwareCreateProcessTap(description, &tap)
        note("create tap", status)
        guard status == noErr, let output = Self.outputUID() else { return close() }
        // A tap can only be read through a private device that contains it.
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Interesting Notch beat tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: output,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        status = AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device)
        note("create device", status)
        guard status == noErr else { return close() }
        var frames: UInt32 = 512  // about a hundredth of a second per block, which the tracker's timing assumes
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyBufferFrameSize, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)
        status = AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue, { [weak self] _, input, _, _, _ in self?.hear(input) })
        note("create reader", status)
        guard status == noErr, let proc else { return close() }
        status = AudioDeviceStart(device, proc)
        note("start", status)
        if status != noErr { close() }
    }

    private func close() {
        if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
        proc = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device); device = AudioObjectID(kAudioObjectUnknown) }
        if #available(macOS 14.2, *), tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        tap = AudioObjectID(kAudioObjectUnknown)
        os_unfair_lock_lock(&lock)
        hearing = false
        os_unfair_lock_unlock(&lock)
    }

    private func hear(_ input: UnsafePointer<AudioBufferList>) {
        var total: Float = 0, low: Float = 0, count = 0
        for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)) {
            guard let data = buffer.mData else { continue }
            let n = Int(buffer.mDataByteSize) / MemoryLayout<Float32>.size
            let samples = data.bindMemory(to: Float32.self, capacity: n)
            for i in 0..<n {
                let x = samples[i]
                lowPass += 0.02 * (x - lowPass)  // keeps the bass, where the kick drum lives
                low += lowPass * lowPass
                total += x * x
            }
            count += n
        }
        guard count > 0 else { return }
        let loud = Double((total / Float(count)).squareRoot())
        os_unfair_lock_lock(&lock)
        tracker.feed(bass: Double(low / Float(count)), loud: loud, at: ProcessInfo.processInfo.systemUptime)
        if loud > 0.0005 { hearing = true }
        os_unfair_lock_unlock(&lock)
    }

    private static func outputUID() -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr else { return nil }
        address.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &uid) == noErr, let uid else { return nil }
        return uid.takeRetainedValue() as String
    }
}

/// Picks dance moves to suit the music and blends from one into the next. The moves, the skeleton and the
/// drawing live in Dance.swift, which is generated from the dance lab.
@MainActor
final class Choreographer {
    static let shared = Choreographer()

    private typealias Playing = (phrase: DancePhrase, start: CGFloat)
    private var picker = DancePicker(seed: .random(in: .min ... .max))
    private var current: Playing?
    private var previous: Playing?
    private var until: CGFloat = 0
    private var newSong = false, bigHit = false
    private var usual = 0.0            // the loudness of the last few seconds, to notice a jump
    private(set) var face = "happy"
    private var rest: CGFloat = 1      // 1 = standing still (paused), 0 = dancing; eased, so it never snaps
    private var lastTime = 0.0, lastLog = 0.0
    private var watching: AnyCancellable?, songs: AnyCancellable?

    private static let blend: CGFloat = 0.5   // beats taken to flow out of one move into the next
    // Head-only pictures: a face with hands or a body in it would not sit on the dancer's shoulders.
    private static let lively = ["big_happy", "wink", "tongue_out", "face_with_starry_eyes", "face_with_tears_of_joy",
                                 "winking_face_with_stuck_out_tongue", "smiling_face_with_heart_shaped_eyes", "surprise"]
    private static let mellow = ["happy", "pleasant_neutral", "one_raised_eyebrow", "front_pucker", "pursed_lips",
                                 "smiling_face_with_smiling_eyes_and_three_hearts", "grizzled"]

    private init() {
        // Listen only while something is playing.
        watching = MusicManager.shared.$isPlaying.removeDuplicates().sink { playing in
            playing ? BeatListener.shared.start() : BeatListener.shared.stop()
        }
        songs = MusicManager.shared.$songTitle.removeDuplicates().dropFirst().sink { [weak self] _ in self?.newSong = true }
    }

    func pose(at t: Double, playing: Bool) -> DancePose {
        let heard = BeatListener.shared.now(at: t)
        if UserDefaults.standard.bool(forKey: "debugBrain"), t - lastLog > 2 {
            lastLog = t
            os_log("%{public}@", "Beat hearing=\(heard.hearing) locked=\(heard.locked) bpm=\(Int(heard.bpm)) level=\(String(format: "%.2f", heard.level)) move=\(current?.phrase.look ?? "-")")
        }
        let dt = CGFloat(min(0.1, max(0, t - lastTime)))
        lastTime = t
        rest += ((playing ? 0 : 1) - rest) * min(1, dt * 4)

        let b = CGFloat(heard.beat)
        // A jump in loudness or a new song cuts the phrase short at the next beat, once the last change has settled.
        if heard.hearing, heard.level > usual + 0.22, picker.accentReady { bigHit = true }
        usual += (heard.level - usual) * Double(dt) / 4
        if newSong || bigHit, let current { until = min(until, max(b, current.start + 1).rounded(.up)) }
        if current == nil || b >= until { choose(at: b, level: heard.level) }
        guard let current else { return .standing }
        var pose = current.phrase.pose(at: b - current.start)
        if let previous, b - current.start < Self.blend {
            let u = (b - current.start) / Self.blend, before = previous.phrase.pose(at: b - previous.start)
            pose = .mix(before, pose.unwound(toward: before), u * u * (3 - 2 * u))
        }
        if rest > 0.001 {  // paused: settle into standing, breathing a little
            var idle = DancePose.standing
            idle.pelvisY = -0.012 + 0.008 * CGFloat(sin(t * 2))
            pose = .mix(pose, idle.unwound(toward: pose), rest)
        }
        return pose
    }

    private func choose(at b: CGFloat, level: Double) {
        let phrase = picker.next(level: level, hit: newSong || bigHit), start = b.rounded(.down)
        (newSong, bigHit) = (false, false)
        previous = current
        current = (phrase, start)
        until = start + phrase.beats
        let tier = DancePicker.tier(level)
        face = (tier == 2 ? Self.lively : tier == 1 ? Self.lively + Self.mellow : Self.mellow).randomElement() ?? "happy"
    }
}

/// The dancer beside the notch while music plays.
struct DancingMemoji: View {
    static let width: CGFloat = 48
    let height: CGFloat
    @ObservedObject private var music = MusicManager.shared
    @ObservedObject private var dancer = Dancer3D.shared

    var body: some View {
        Group {
            switch dancer.state {
            case .loading: Color.clear
            case .ready: Dancer3DView()
            case .unavailable: flat
            }
        }
        .frame(width: Self.width, height: height)
    }

    /// The drawn 2D dancer, for a Mac where the 3D one cannot run.
    private var flat: some View {
        TimelineView(.animation) { _ in
            let pose = Choreographer.shared.pose(at: ProcessInfo.processInfo.systemUptime, playing: music.isPlaying)
            let head = Memoji.cgImage("memoji_" + Choreographer.shared.face)
            Canvas { context, size in
                context.withCGContext { cg in
                    cg.translateBy(x: 0, y: size.height)   // the dancer is drawn with y going up
                    cg.scaleBy(x: 1, y: -1)
                    drawDancer(pose, in: cg, stage: DanceStage(rect: CGRect(origin: .zero, size: size)), head: head)
                }
            }
        }
    }
}

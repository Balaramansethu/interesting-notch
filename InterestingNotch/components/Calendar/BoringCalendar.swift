//
//  BoringCalendar.swift
//  InterestingNotch
//
//  Created by Harsh Vardhan  Goswami  on 08/09/24.
//

import Defaults
import SwiftUI

struct Config: Equatable {
    //    var count: Int = 10  // 3 days past + today + 7 days future
    var past: Int = 7
    var future: Int = 14
    var steps: Int = 1  // Each step is one day
    var spacing: CGFloat = 0
    var showsText: Bool = true
    var offset: Int = 2  // Number of dates to the left of the selected date
}

struct WheelPicker: View {
    @EnvironmentObject var vm: BoringViewModel
    @Binding var selectedDate: Date
    @State private var scrollPosition: Int?
    @State private var haptics: Bool = false
    @State private var byClick: Bool = false
    let config: Config

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: config.spacing) {
                let spacerNum = config.offset
                let dateCount = totalDateItems()
                let totalItems = dateCount + 2 * spacerNum
                ForEach(0..<totalItems, id: \.self) { index in
                    if index < spacerNum || index >= spacerNum + dateCount {
                        // Leading/trailing spacers sized to match a date cell
                        Spacer()
                            .frame(width: 24, height: 24)
                            .id(index)
                    } else {
                        let date = dateForItemIndex(index: index, spacerNum: spacerNum)
                        let isSelected = Calendar.current.isDate(date, inSameDayAs: selectedDate)
                        dateButton(date: date, isSelected: isSelected, id: index) {
                            selectedDate = date
                            byClick = true
                            withAnimation {
                                scrollPosition = index
                            }
                            if Defaults[.enableHaptics] {
                                haptics.toggle()
                            }
                        }
                    }
                }
            }
            .frame(height: 50)
            .scrollTargetLayout()
        }
        .scrollIndicators(.never)
        .scrollPosition(id: $scrollPosition, anchor: .center)
        .scrollTargetBehavior(.viewAligned)  // Ensures scroll view snaps the centered view
        .safeAreaPadding(.horizontal)
        .sensoryFeedback(.alignment, trigger: haptics)
        .onChange(of: scrollPosition) { oldValue, newValue in
            if !byClick {
                handleScrollChange(newValue: newValue, config: config)
            } else {
                byClick = false
            }
        }
        .onAppear {
            scrollToToday(config: config)
        }
        // When parent updates the bound selectedDate (e.g., view reopen), center the wheel on it
        .onChange(of: selectedDate) { _, newValue in
            let targetIndex = indexForDate(newValue)
            if scrollPosition != targetIndex {
                byClick = true
                withAnimation {
                    scrollPosition = targetIndex
                }
            }
        }
    }

    private func dateButton(
        date: Date, isSelected: Bool, id: Int, onClick: @escaping () -> Void
    ) -> some View {
        let isToday = Calendar.current.isDateInToday(date)
        return Button(action: onClick) {
            VStack(spacing: 8) {
                dayText(date: dateToString(for: date), isToday: isToday, isSelected: isSelected)
                dateCircle(date: date, isToday: isToday, isSelected: isSelected)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 4)
            .background(isSelected ? Color.effectiveAccentBackground : Color.clear)
            .cornerRadius(8)
        }
        .buttonStyle(PlainButtonStyle())
        .id(id)
    }

    private func dayText(date: String, isToday: Bool, isSelected: Bool) -> some View {
        Text(date)
            .font(.caption)
            .foregroundColor(isSelected ? .white : Color(white: 0.65))
    }

    private func dateCircle(date: Date, isToday: Bool, isSelected: Bool) -> some View {
        ZStack {
            Circle()
                .fill(isToday ? Color.effectiveAccent : .clear)
                .frame(width: 20, height: 20)
                .overlay(
                    Circle()
                        .stroke(Color.gray.opacity(0.3), lineWidth: 0)
                )
            Text("\(date.date)")
                .font(.body)
                .fontWeight(.medium)
                .foregroundColor(isSelected ? .white : Color(white: isToday ? 0.9 : 0.65))
        }
    }

    func handleScrollChange(newValue: Int?, config: Config) {
        guard let newIndex = newValue else { return }
        let spacerNum = config.offset
        let dateCount = totalDateItems()
        guard (spacerNum..<(spacerNum + dateCount)).contains(newIndex) else { return }
        let date = dateForItemIndex(index: newIndex, spacerNum: spacerNum)
        if !Calendar.current.isDate(date, inSameDayAs: selectedDate) {
            selectedDate = date
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }

    private func scrollToToday(config: Config) {
        let today = Date()
        byClick = true
        scrollPosition = indexForDate(today)
        selectedDate = today
    }

    // MARK: - Index/Date mapping with steps and spacers
    private func indexForDate(_ date: Date) -> Int {
        let spacerNum = config.offset
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let startDate = cal.startOfDay(for: cal.date(byAdding: .day, value: -config.past, to: today) ?? today)
        let target = cal.startOfDay(for: date)
        let days = cal.dateComponents([.day], from: startDate, to: target).day ?? 0
        let stepIndex = max(0, min(days / max(config.steps, 1), totalDateItems() - 1))
        return spacerNum + stepIndex
    }

    private func dateForItemIndex(index: Int, spacerNum: Int) -> Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let startDate = cal.date(byAdding: .day, value: -config.past, to: today) ?? today
        let stepIndex = index - spacerNum
        return cal.date(byAdding: .day, value: stepIndex * max(config.steps, 1), to: startDate) ?? today
    }

    private func totalDateItems() -> Int {
        let range = config.past + config.future
        let step = max(config.steps, 1)
        return Int(ceil(Double(range) / Double(step))) + 1
    }

    private func dateToString(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "E"
        return formatter.string(from: date)
    }
}

struct CalendarView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var calendarManager = CalendarManager.shared
    @State private var selectedDate = Date()

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading) {
                    Text(selectedDate.formatted(.dateTime.month(.abbreviated)))
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                    Text(selectedDate.formatted(.dateTime.year()))
                        .font(.title3)
                        .fontWeight(.light)
                        .foregroundColor(Color(white: 0.65))
                }

                ZStack(alignment: .top) {
                    WheelPicker(selectedDate: $selectedDate, config: Config())
                    HStack(alignment: .top) {
                        LinearGradient(
                            colors: [Color.black, .clear], startPoint: .leading, endPoint: .trailing
                        )
                        .frame(width: 20)
                        Spacer()
                        LinearGradient(
                            colors: [.clear, Color.black], startPoint: .leading, endPoint: .trailing
                        )
                        .frame(width: 20)
                    }
                }
            }

            let filteredEvents = EventListView.filteredEvents(
                events: calendarManager.events
            )
            if filteredEvents.isEmpty {
                EmptyEventsView(selectedDate: selectedDate)
                Spacer(minLength: 0)
            } else {
                EventListView(events: calendarManager.events)
            }
        }
        .listRowBackground(Color.clear)
        .frame(height: 120)
        .onChange(of: selectedDate) {
            Task {
                await calendarManager.updateCurrentDate(selectedDate)
            }
        }
        .onChange(of: vm.notchState) { _, _ in
            Task {
                await calendarManager.updateCurrentDate(Date.now)
                selectedDate = Date.now
            }
        }
        .onAppear {
            Task {
                await calendarManager.updateCurrentDate(Date.now)
                selectedDate = Date.now
            }
        }
    }
}

struct EmptyEventsView: View {
    let selectedDate: Date
    
    var body: some View {
        VStack {
            Image(systemName: "calendar.badge.checkmark")
                .font(.title)
                .foregroundColor(Color(white: 0.65))
            Text(Calendar.current.isDateInToday(selectedDate) ? "No events today" : "No events")
                .font(.subheadline)
                .foregroundColor(.white)
            Text("Enjoy your free time!")
                .font(.caption)
                .foregroundColor(Color(white: 0.65))
        }
    }
}

struct EventListView: View {
    @Environment(\.openURL) private var openURL
    @ObservedObject private var calendarManager = CalendarManager.shared
    @ObservedObject private var countdown = MeetingCountdown.shared  // custom: skipped meetings
    let events: [EventModel]
    @Default(.autoScrollToNextEvent) private var autoScrollToNextEvent
    @Default(.showFullEventTitles) private var showFullEventTitles


    static func filteredEvents(events: [EventModel]) -> [EventModel] {
        events.filter { event in
            if event.type.isReminder {
                if case .reminder(let completed) = event.type {
                    return !completed || !Defaults[.hideCompletedReminders]
                }
            }
            // Filter out all-day events if setting is enabled
            if event.isAllDay && Defaults[.hideAllDayEvents] {
                return false
            }
            return true
        }
    }

    private var filteredEvents: [EventModel] {
        Self.filteredEvents(events: events)
    }

    private func scrollToRelevantEvent(proxy: ScrollViewProxy) {
        let now = Date()
        // Determine a single target using preferred search order:
        // 1) first non-all-day upcoming/in-progress event
        // 2) first all-day event
        // 3) last event (fallback)
        let nonAllDayUpcoming = filteredEvents.first(where: { !$0.isAllDay && $0.end > now })
        let firstAllDay = filteredEvents.first(where: { $0.isAllDay })
        let lastEvent = filteredEvents.last
        guard let target = nonAllDayUpcoming ?? firstAllDay ?? lastEvent else { return }

        Task { @MainActor in
            withTransaction(Transaction(animation: nil)) {
                proxy.scrollTo(target.id, anchor: .top)
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(filteredEvents) { event in
                    Button(action: {
                        if countdown.isSkipped(event) {
                            countdown.restore(event)  // custom: click a skipped meeting to bring it back
                        } else if let url = event.calendarAppURL() {
                            openURL(url)
                        }
                    }) {
                        eventRow(event)
                            .opacity(countdown.isSkipped(event) ? 0.4 : 1)
                            .overlay(alignment: .trailing) {
                                if countdown.isSkipped(event) {
                                    Text("Skipped").font(.caption2).foregroundStyle(.secondary)
                                        .padding(.horizontal, 4).background(Color.black)
                                }
                            }
                    }
                    .id(event.id)
                    .padding(.leading, -5)
                    .buttonStyle(PlainButtonStyle())
                    .listRowSeparator(.automatic)
                    .listRowSeparatorTint(.gray.opacity(0.2))
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollIndicators(.never)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .onAppear {
                scrollToRelevantEvent(proxy: proxy)
            }
            .onChange(of: filteredEvents) { _, _ in
                scrollToRelevantEvent(proxy: proxy)
            }
        }
        Spacer(minLength: 0)
    }

    private func eventRow(_ event: EventModel) -> some View {
        if event.type.isReminder {
            let isCompleted: Bool
            if case .reminder(let completed) = event.type {
                isCompleted = completed
            } else {
                isCompleted = false
            }
            return AnyView(
                HStack(spacing: 8) {
                    ReminderToggle(
                        isOn: Binding(
                            get: { isCompleted },
                            set: { newValue in
                                Task {
                                    await calendarManager.setReminderCompleted(
                                        reminderID: event.id, completed: newValue
                                    )
                                }
                            }
                        ),
                        color: Color(event.calendar.color)
                    )
                    .opacity(1.0)  // Ensure the toggle is always fully opaque
                    HStack {
                        Text(event.title)
                            .font(.callout)
                            .foregroundColor(.white)
                            .lineLimit(showFullEventTitles ? nil : 1)
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 4) {
                            if event.isAllDay {
                                Text("All-day")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            } else {
                                Text(event.start, style: .time)
                                    .foregroundColor(.white)
                                    .font(.caption)
                            }
                        }
                    }
                    .opacity(
                        isCompleted
                            ? 0.4
                            : event.start < Date.now && Calendar.current.isDateInToday(event.start)
                                ? 0.6 : 1.0
                    )
                }
                .padding(.vertical, 4)
            )
        } else {
            return AnyView(
                HStack(alignment: .top, spacing: 4) {
                    Rectangle()
                        .fill(Color(event.calendar.color))
                        .frame(width: 3)
                        .cornerRadius(1.5)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(.callout)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                            .lineLimit(showFullEventTitles ? nil : 2)

                        if let location = event.location, !location.isEmpty {
                            Text(location)
                                .font(.caption)
                                .foregroundColor(Color(white: 0.65))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        if event.isAllDay {
                            Text("All-day")
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundColor(.white)
                                .lineLimit(1)
                        } else {
                            Text(event.start, style: .time)
                                .foregroundColor(.white)
                            Text(event.end, style: .time)
                                .foregroundColor(Color(white: 0.65))
                        }
                    }
                    .font(.caption)
                    .frame(minWidth: 44, alignment: .trailing)
                }
                .opacity(
                    event.eventStatus == .ended && Calendar.current.isDateInToday(event.start)
                        ? 0.6 : 1.0)
            )
        }
    }
}

struct ReminderToggle: View {
    @Binding var isOn: Bool
    var color: Color

    var body: some View {
        Button(action: {
            isOn.toggle()
        }) {
            ZStack {
                // Outer ring
                Circle()
                    .strokeBorder(color, lineWidth: 2)
                    .frame(width: 14, height: 14)
                // Inner fill
                if isOn {
                    Circle()
                        .fill(color)
                        .frame(width: 8, height: 8)
                }
                Circle()
                    .fill(Color.black.opacity(0.001))
                    .frame(width: 14, height: 14)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .padding(0)
        .accessibilityLabel(isOn ? "Mark as incomplete" : "Mark as complete")
    }
}

#Preview {
    CalendarView()
        .frame(width: 215, height: 130)
        .background(.black)
        .environmentObject(BoringViewModel())
}

// MARK: - Custom build: "Next up" card. Shows the next meeting big; "+N later" opens the full day list.

struct CalendarPane: View {
    @State private var showFullDay = false  // resets to the card each time the notch reopens

    var body: some View {
        if showFullDay {
            CalendarView()
        } else {
            NextUpCard(showFullDay: $showFullDay)
        }
    }
}

struct NextUpCard: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @Binding var showFullDay: Bool
    @Environment(\.openURL) private var openURL

    @ObservedObject private var countdown = MeetingCountdown.shared  // skipped meetings
    @State private var tick = Int.random(in: 0..<1000)  // which face is showing
    @State private var lineTick = Int.random(in: 0..<1000)  // random start so reopening doesn't repeat
    //    // which line is showing (fades; the face swaps while hidden)
    @State private var wiggle = 0.0    // wave tilt in degrees
    @State private var bye: String?    // goodbye pose shown just before it leaves
    @State private var dx: CGFloat = 0 // Memoji position and size; changed by the moves below
    @State private var dy: CGFloat = 2
    @State private var scale: CGFloat = 1
    @State private var busy = false    // a move is playing

    /// Timed meetings that haven't ended yet, soonest first.
    static func upcoming(_ events: [EventModel], now: Date) -> [EventModel] {
        events.filter { event in
            guard !event.isAllDay, case .event = event.type else { return false }
            return event.end > now
        }.sorted { $0.start < $1.start }
    }

    static func headline(start: Date, now: Date) -> String {
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return "Happening now" }
        if minutes < 60 { return "Next up · in \(minutes)m" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "Next up · in \(hours)h" : "Next up · in \(hours)h \(rest)m"
    }

    /// Faces and lines for the moment, in the owner's chosen style. `secondsLeft` nil = nothing left today.
    /// Each mood has the same number of English and Thanglish lines.
    static func mood(secondsLeft: TimeInterval?, meetingsLeft: Int) -> (faces: [String], lines: [String]) {
        guard let secondsLeft else {
            return (["person_meditating", "victory_hand", "face_with_party_horn", "big_happy", "chefs_kiss", "proud", "halo", "face_with_tears_of_joy", "fist_bump", "finger_heart", "happy_person_raising_one_hand", "tongue_out"], Quips.lines([
                "You survived, {name}",
                "Free at last, {name}",
                "Go touch grass, {name}",
                "Achievement unlocked: survived, {name}",
                "{name} has left the chat",
                "Log off before they find you, {name}",
                "Close the laptop, {name}. Slowly.",
                "No more meetings. Is this joy, {name}?",
                "You may be a person again, {name}",
                "Calendar's empty. Suspicious, {name}",
                "Go outside. The sun misses you, {name}",
                "That's a wrap, {name}",
                "Nothing left to dodge, {name}",
                "Mentally clocked out hours ago, {name}",
            ], [
                "Vera level, {name}",
                "Mass ah mudichita, {name}",
                "Semma {name}, semma",
                "Thalaivaa! Mudinjiruchu",
                "Veetukku po, {name}",
                "Jolly ah iru, {name}",
                "Inniki quota over, {name}",
                "Laptop ah moodu, {name}",
                "Kalakkita {name}",
                "Biriyani time, {name}",
                "Tea kadai ku po, {name}",
                "Ini enna, thoongu {name}",
                "Sirappu, miga sirappu {name}",
                "Inime un time dhaan, {name}",
            ], count: meetingsLeft))
        }
        switch secondsLeft {
        case ..<0:
            return (["technologist", "thumbs_up", "face_with_rolling_eyes", "shushing_face", "hushed_face", "person_gossiping", "pursed_lips", "one_raised_eyebrow", "face_with_hand_over_mouth", "pleasant_neutral", "head_tilt"], Quips.lines([
                "You're on mute, {name}",
                "Nod and smile, {name}",
                "Could've been an email, {name}",
                "Pray for {name}",
                "Smile and wave, {name}",
                "Can you hear me? {name} can't",
                "Any questions? Please no, {name}",
                "Let's take it offline, {name}",
                "They said quick call, {name}",
                "Look alive, {name}",
                "Camera off, snack on, {name}",
                "Say great point and survive, {name}",
                "Is this still going, {name}?",
                "Blink twice if you need help, {name}",
            ], [
                "Ennamma ippadi panreengale ma",
                "Unmute pannu da, {name}",
                "Screen share aagudha, {name}?",
                "Purinja maari thalai aattu, {name}",
                "Camera off, saapadu on, {name}",
                "Yaaru pa adhu background la?",
                "Idhu eppo mudiyum, {name}?",
                "Network issue nu sollu, {name}",
                "Aama aama nu sollu, {name}",
                "Enna nadakkudhu inga, {name}?",
                "Sollunga sir, sollunga",
                "Any questions? Venaam, {name}",
                "Quick call nu sonnanga, {name}",
                "Thoongadha da, {name}",
            ], count: meetingsLeft))
        case 0..<900:
            return (["grinning_face_with_sweat", "face_screaming_in_fear", "exploding_head", "dizzy_birds", "crying_face", "folded_hands", "person_nervous", "face_with_symbols_over_mouth", "surprise", "crossed_fingers"], Quips.lines([
                "You are cooked, {name}",
                "No escape now, {name}",
                "Camera on, pants on, {name}",
                "{name}.exe has stopped working",
                "Game over, {name}",
                "Mic check, {name}. Mic check",
                "Brace yourself, {name}",
                "This is the bad place, {name}",
                "Abandon hope, {name}",
                "Too late to fake a fever, {name}",
                "At least wear a shirt, {name}",
                "It's showtime, {name}. Sadly.",
                "Deep breath. Okay, panic, {name}",
                "Should've prepared, {name}",
            ], [
                "Vada poche, {name}",
                "Aahaan... sikkita {name}",
                "Mudiyala {name}, mudiyala",
                "Sethaan da sekaru",
                "Aapu ready, {name}",
                "Oduda {name}, oduda",
                "Poche poche, ellam poche",
                "Kadavule, {name} va kaapathu",
                "Enna panna pora, {name}?",
                "Thappikka mudiyadhu, {name}",
                "Shirt aachum podu, {name}",
                "Bayama iruka? Irukanum, {name}",
                "Sanga oodhitaanga, {name}",
                "5 nimisham dhaan, {name}",
            ], count: meetingsLeft))
        case 900..<3600:
            return (["thinking_face", "person_nervous", "face_with_rolling_eyes", "person_with_lightbulb", "one_raised_eyebrow", "hands_on_hips", "crossed_fingers", "person_tipping_hand", "annoyed"], Quips.lines([
                "Got your update ready, {name}?",
                "Start looking busy, {name}",
                "Rehearse your excuses, {name}",
                "It's giving unprepared, {name}",
                "Tick tock, {name}",
                "Say almost done, {name}. Classic.",
                "What did you do yesterday, {name}?",
                "Push one commit. Any commit, {name}",
                "Open Jira and look worried, {name}",
                "Blame a blocker, {name}",
                "Is it building, {name}? Is it?",
                "Time to invent progress, {name}",
                "Practice your no-updates face, {name}",
                "The clock is judging you, {name}",
            ], [
                "Ippove kanna kattudhe, {name}",
                "Enna solla pora, {name}?",
                "Edhavadhu pannu, {name}",
                "Status: in progress nu sollu",
                "Yesterday enna panna, {name}?",
                "Kadhai ready ah, {name}?",
                "Jira va paaru da, {name}",
                "Almost done nu sollidalam, {name}",
                "Build aagudha, {name}?",
                "Time aaguthu, {name}",
                "Oru commit aachum podu, {name}",
                "Blocker irukku nu sollu, {name}",
                "Vela paakara maari nadi, {name}",
                "Innum konjam neram dhaan, {name}",
            ], count: meetingsLeft))
        default:
            if meetingsLeft >= 4 {
                return (["person_face_palm", "exploding_head", "person_shrugging", "face_with_steam_from_nose", "pouting_face", "talk_to_the_hand", "person_gesturing_no", "thumbs_down", "crying_face", "person_with_tissue", "annoyed", "dizzy_birds"], Quips.lines([
                    "You are cooked today, {name}",
                    "{n} meetings. Good luck, {name}",
                    "Cancel your plans, {name}",
                    "Forget about touching grass today, {name}",
                    "This is fine, {name}. Everything is fine",
                    "Rest in meetings, {name}",
                    "Productivity? Never heard of her, {name}",
                    "Who scheduled this, {name}? Who?",
                    "Lunch is a rumour today, {name}",
                    "Your calendar is a crime scene, {name}",
                    "Make the coffee stronger, {name}",
                    "{n} meetings and zero work, {name}",
                    "Today is not your day, {name}",
                    "Call in sick. Too late, {name}",
                ], [
                    "Enna koduma {name} idhu",
                    "Inniki full ah meeting dhaan, {name}",
                    "Vela eppo paakaradhu, {name}?",
                    "Calendar ah paatha bayama irukku",
                    "{n} meeting ah? Saavadi, {name}",
                    "Leave pottudu, {name}",
                    "Yaaru da idha schedule pannadhu?",
                    "Saapadu time kooda illa, {name}",
                    "Meeting ku meeting, {name}",
                    "Inniki un naal illa, {name}",
                    "Nee paavam da, {name}",
                    "Productivity? Marandhudu, {name}",
                    "Kaapi extra strong ah podu, {name}",
                    "Oru naal podhuma, {name}?",
                ], count: meetingsLeft))
            }
            if secondsLeft < 3 * 3600 {
                return (["head_in_clouds", "smirk", "wink", "person_shrugging", "happy", "pleasant_neutral", "hugging_face", "peekaboo", "tongue_out", "callMe", "beKind"], Quips.lines([
                    "Enjoy the peace, {name}",
                    "Calm before the stand-up, {name}",
                    "Still time to vanish, {name}",
                    "Focus, {name}. Focus",
                    "Deep work mode on, {name}",
                    "No reels, {name}. I'm watching",
                    "Drink some water, {name}",
                    "Have you eaten, {name}?",
                    "Nobody needs you yet. Enjoy, {name}",
                    "Do one real thing, {name}",
                    "Stretch. You're a shrimp, {name}",
                    "This is the good part, {name}",
                    "Go for a walk, {name}",
                    "Quiet hours. Don't waste them, {name}",
                ], [
                    "Tea innum varala, {name}",
                    "Summa iru {name}, time irukku",
                    "Oru tea saapdu, {name}",
                    "Ippo relax, apram paathukalam",
                    "Konjam vela paaru, {name}",
                    "Time irukku nu thoongadha, {name}",
                    "Chill pannu maapi",
                    "Light ah oru walk po, {name}",
                    "Reels paakadha, {name}",
                    "Ippo dhaan nalla time, {name}",
                    "Yaarum disturb pannala, enjoy",
                    "Saaptiya, {name}?",
                    "Thanni kudi, {name}",
                    "Nimmadhi ah iru, {name}",
                ], count: meetingsLeft))
            }
            return (["sleeping_face", "yawn", "head_in_clouds", "person_meditating", "halo", "hushed_face", "shushing_face"], Quips.lines([
                "Sleep while you can, {name}",
                "Not your problem yet, {name}",
                "Future {name} will deal with it",
                "Rest now, cooked tomorrow, {name}",
                "Why are you awake, {name}?",
                "Put the phone down, {name}",
                "It's hours away. Breathe, {name}",
                "Go to bed, {name}",
                "Nothing is on fire yet, {name}",
                "Dream of cancelled meetings, {name}",
                "Laptop down, {name}",
                "Tomorrow's problem, {name}",
                "You're early. Suspiciously early, {name}",
                "Enjoy the silence, {name}",
            ], [
                "Thoongu {name}, thoongu",
                "Naalaikku paathukalam, {name}",
                "Innum neraya time irukku",
                "Ippo edhukku tension, {name}?",
                "Poi thoongu da, {name}",
                "Kavalai padadha, {name}",
                "Apram paathukalam, {name}",
                "Nimmadhi ah thoongu, {name}",
                "Laptop ah vidu, {name}",
                "Meeting ah? Adhu apram",
                "Raathiri la enna vela, {name}?",
                "Kanavu kaanu, {name}",
                "Yen innum mulichiruka, {name}?",
                "Kaalaila paakalam, {name}",
            ], count: meetingsLeft))
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let upcoming = Self.upcoming(calendarManager.events, now: context.date).filter { !countdown.isSkipped($0) }
            let next = upcoming.first
            let mood = Self.mood(secondsLeft: next.map { $0.start.timeIntervalSince(context.date) }, meetingsLeft: upcoming.count)
            ZStack(alignment: .bottomTrailing) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(next.map { Self.headline(start: $0.start, now: context.date) } ?? "Today")
                        Spacer()
                        Button(upcoming.count > 1 ? "+\(upcoming.count - 1) later" : "Full day") {
                            withAnimation(.smooth) { showFullDay = true }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.85))
                        if let next {
                            Button { withAnimation(.smooth) { countdown.skip(next) } } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(Color.white.opacity(0.14)))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Skip this meeting (notch only)")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Text(next?.title ?? "Nothing else today")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .padding(.trailing, 24)
                        .onTapGesture { if let url = next?.calendarAppURL() { openURL(url) } }

                    // A step of 5 shares no factor with 14 or 28 lines, so it walks every line in a mixed order before any repeats.
                    Text(mood.lines[(lineTick * 5) % mood.lines.count])
                        .font(.caption.italic())
                        .foregroundStyle(Color(red: 0.91, green: 0.84, blue: 0.66))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)  // wrap to the next line; never cut the joke with "…"
                        .padding(.trailing, 76)
                        .id(lineTick)
                        .transition(.opacity)

                    Spacer(minLength: 0)

                    PetBars()

                    if let next {
                        HStack(spacing: 6) {
                            Text("\(next.start.formatted(date: .omitted, time: .shortened)) – \(next.end.formatted(date: .omitted, time: .shortened))")
                                .lineLimit(1)
                            if (next.location ?? "").localizedCaseInsensitiveContains("teams") {
                                Image(systemName: "video.fill")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(12)

                // The Memoji peeks from the corner, waves bye, ducks, and pops back with a new face.
                Memoji.image("memoji_" + (bye ?? mood.faces[(tick * 13) % mood.faces.count]))  // 13 shares no factor with any list size
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .scaleEffect(scale, anchor: .bottom)
                    .rotationEffect(.degrees(wiggle), anchor: .bottom)
                    .padding(.trailing, 4)  // stay inside the card so hands aren't cut
                    .offset(x: dx, y: dy)
                    .onTapGesture { Task { await swap() } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .task { await calendarManager.updateCurrentDate(Date.now) }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                await fidget()
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                await swap()
            }
        }
    }

    private static let hiddenY: CGFloat = 96
    private static let hiddenX: CGFloat = 100
    private static let byes = ["person_waving", "victory_hand", "face_blowing_a_kiss", "callMe", "wink", "thumbs_up"]

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    /// A small move while standing: hop, tilt or squish.
    @MainActor private func fidget() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let quick = Animation.spring(response: 0.25, dampingFraction: 0.5)
        switch Int.random(in: 0..<3) {
        case 0: withAnimation(quick) { dy = -6 }
        case 1: withAnimation(quick) { wiggle = Bool.random() ? 10 : -10 }
        default: withAnimation(quick) { scale = 1.12 }
        }
        await pause(0.3)
        withAnimation(quick) { dy = 2; wiggle = 0; scale = 1 }
        await pause(0.3)
    }

    /// Say bye, leave one of four ways, come back one of four ways with the next face and line.
    @MainActor private func swap() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        bye = Self.byes.randomElement()
        withAnimation(.easeInOut(duration: 0.22).repeatCount(5, autoreverses: true)) { wiggle = 9 }
        await pause(1.2)

        switch Int.random(in: 0..<4) {
        case 0:  // duck
            withAnimation(.easeIn(duration: 0.3)) { dy = Self.hiddenY }
        case 1:  // slide out to the side
            withAnimation(.easeIn(duration: 0.3)) { dx = Self.hiddenX }
        case 2:  // spin and shrink away
            withAnimation(.easeIn(duration: 0.4)) { scale = 0.01; wiggle = 360 }
        default:  // little jump, then drop
            withAnimation(.easeOut(duration: 0.15)) { dy = -12 }
            await pause(0.15)
            withAnimation(.easeIn(duration: 0.3)) { dy = Self.hiddenY }
        }
        await pause(0.5)

        // Hidden now: swap the face and set the starting spot with no animation, so nothing replays.
        let entrance = Int.random(in: 0..<4)
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            bye = nil; wiggle = 0; tick += 1
            dx = entrance == 1 ? Self.hiddenX : 0
            dy = entrance == 1 || entrance == 2 ? 2 : Self.hiddenY
            scale = entrance == 2 ? 0.01 : 1
        }
        withAnimation(.easeInOut(duration: 0.3)) { lineTick += 1 }

        let bouncy = Animation.spring(response: 0.5, dampingFraction: 0.5)
        if entrance == 3 {  // peekaboo: half up, look around, then all the way
            withAnimation(.easeOut(duration: 0.3)) { dy = 44 }
            await pause(0.8)
        }
        withAnimation(bouncy) { dx = 0; dy = 2; scale = 1 }
        await pause(0.5)
    }
}

/// Custom build: the Memoji pet's energy (refilled by breaks) and water (tap the drop after you drink).
struct PetBars: View {
    @ObservedObject private var brain = MemojiBrain.shared

    var body: some View {
        HStack(spacing: 8) {
            bar("bolt.fill", brain.energy, .yellow)
                .help("Energy: take a 3 minute break to refill")
            Button { brain.drinkWater() } label: { bar("drop.fill", brain.water, .cyan) }
                .buttonStyle(.plain)
                .help("Water: tap after you drink")
        }
    }

    private func bar(_ icon: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 8)).foregroundStyle(color)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.15))
                Capsule().fill(value < 0.2 ? Color.red : color).frame(width: 26 * value)
            }
            .frame(width: 26, height: 4)
        }
    }
}

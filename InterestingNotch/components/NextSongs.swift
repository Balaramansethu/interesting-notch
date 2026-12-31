// Custom: rest the pointer on the next-song button to see the coming songs in a glass panel under the notch.
// Spotify does not tell other apps its queue, so this reads it from Spotify's web service after a one-time sign-in.
import AppKit
import CryptoKit
import Defaults
import os
import SwiftUI

struct NextSong: Identifiable {
    let id = UUID()
    let title: String, artist: String, art: URL?
}

enum NextUp {
    case songs([NextSong])
    case note(String)  // one plain line instead of a list: not connected, nothing queued, Spotify said no
}

// MARK: - Spotify

@MainActor
final class SpotifyQueue: ObservableObject {
    static let shared = SpotifyQueue()
    /// Spotify sends the browser back to this address after the sign-in page. It must be listed in the Spotify app's settings.
    static let redirect = "interestingnotch-spotify://callback"
    /// `-debugNextSongs YES` on launch shows sample songs, to try the look without signing in.
    static var sampling: Bool { UserDefaults.standard.bool(forKey: "debugNextSongs") }

    @Published private(set) var connected = false
    @Published private(set) var problem = ""  // shown in Settings after a sign-in that did not work

    private struct Tokens: Codable { var access: String, refresh: String, expires: Date, scope: String? }  // scope: what Spotify allowed this sign-in to do
    private struct TokenReply: Decodable { let access_token: String, expires_in: Double, refresh_token: String?, scope: String? }
    private struct QueueReply: Decodable {
        let queue: [Item]
        struct Item: Decodable { let name: String, artists: [Named]?, album: Art?, images: [Picture]?, show: Named? }  // a song or a podcast episode
        struct Named: Decodable { let name: String }
        struct Art: Decodable { let images: [Picture]? }
        struct Picture: Decodable { let url: String }
    }

    private var pending: (state: String, verifier: String)?

    private init() {
        connected = load() != nil
        if Self.sampling { os_log("%{public}@", "SpotifyQueue self-check: \(Self.selfCheck() ? "ok" : "FAILED")") }
    }

    // MARK: Sign-in (OAuth with PKCE: no secret is stored in the app)

    func connect() {
        let id = Defaults[.spotifyClientID].trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.range(of: "^[0-9a-fA-F]{32}$", options: .regularExpression) != nil else {
            problem = "That does not look like a Spotify Client ID. It is 32 letters and digits."
            return
        }
        let verifier = Self.random(48), state = Self.random(16)
        pending = (state, verifier)
        problem = ""
        var page = URLComponents(string: "https://accounts.spotify.com/authorize")!
        page.queryItems = [
            .init(name: "client_id", value: id),
            .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: Self.redirect),
            .init(name: "state", value: state),
            // what is playing and queued (read only), and Liked Songs (see and change, for the heart button)
            .init(name: "scope", value: "user-read-playback-state user-library-read user-library-modify"),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "code_challenge", value: Self.challenge(for: verifier)),
        ]
        if let url = page.url { NSWorkspace.shared.open(url) }
    }

    /// The browser comes back here after the sign-in page.
    func finish(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        os_log("%{public}@", "SpotifyQueue: sign-in page came back, expected=\(pending != nil && value("state") == pending?.state)")
        guard let pending, value("state") == pending.state else { return }  // not the answer to a sign-in this app started
        self.pending = nil
        guard let code = value("code") else { problem = "The Spotify sign-in was cancelled."; return }
        Task {
            let fields = ["grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirect, "code_verifier": pending.verifier]
            if let reply = await token(fields).reply, let refresh = reply.refresh_token {
                save(Tokens(access: reply.access_token, refresh: refresh, expires: Date().addingTimeInterval(reply.expires_in), scope: reply.scope))
            } else {
                problem = "Spotify did not accept the sign-in. Check the Client ID and the redirect address in the Spotify app."
            }
        }
    }

    func forget() {
        try? FileManager.default.removeItem(at: Self.file)
        connected = false
    }

    // MARK: The queue

    func upcoming() async -> NextUp {
        if Self.sampling, !connected {
            return .songs(["First song", "Second song", "Third song"].map { NextSong(title: $0, artist: "Sample", art: nil) })
        }
        let reconnect = "Connect Spotify in Settings → Media to see what's next."
        guard connected else { return .note(reconnect) }
        guard let access = await access() else { return .note(connected ? "Can't reach Spotify right now." : reconnect) }
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/queue")!)
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else {
            return .note("Can't reach Spotify right now.")
        }
        switch http.statusCode {
        case 200: break
        case 401: forget(); return .note(reconnect)
        case 403: return .note("Spotify refused. It needs Premium, and your account listed under the Spotify app's users.")
        case 429: return .note("Spotify is busy. Try again in a bit.")
        default: return .note("Spotify answered with error \(http.statusCode).")
        }
        guard let songs = Self.songs(in: data) else { return .note("Spotify sent something this app can't read.") }
        return songs.isEmpty ? .note("Nothing is queued after this song.") : .songs(songs)
    }

    /// The next three items of Spotify's answer. nil: the answer is not in the shape Spotify documents.
    static func songs(in data: Data) -> [NextSong]? {
        (try? JSONDecoder().decode(QueueReply.self, from: data))?.queue.prefix(3).map { item in
            NextSong(title: item.name,
                     artist: item.artists?.map(\.name).joined(separator: ", ") ?? item.show?.name ?? "",
                     art: ((item.album?.images ?? item.images)?.last?.url).flatMap(URL.init))  // Spotify lists pictures largest first
        }
    }

    // MARK: Liking the playing song (the heart button)

    private var known: (uri: String, liked: Bool)?  // Spotify's last answer, so it is asked once per song

    /// A sign-in made before the heart button existed may read the queue but not touch Liked Songs.
    private var mayLike: Bool { load()?.scope?.contains("user-library-modify") == true }

    /// Whether the song Spotify is playing is in Liked Songs. false also when Spotify can't be asked.
    func playingIsLiked() async -> Bool {
        guard mayLike, let uri = await Self.playingURI() else { return false }
        if known?.uri != uri, let data = await library("GET", "/contains", uri),
           let liked = (try? JSONDecoder().decode([Bool].self, from: data))?.first {
            known = (uri, liked)
        }
        return known?.uri == uri && known?.liked == true
    }

    /// Adds the playing song to Liked Songs, or takes it out.
    func like(_ on: Bool) async {
        guard mayLike else { connect(); return }  // opens Spotify's page, where the user allows it once
        guard let uri = await Self.playingURI(), await library(on ? "PUT" : "DELETE", "", uri) != nil else { return }
        known = (uri, on)
    }

    /// One call to the user's Spotify library. nil: it did not work.
    private func library(_ method: String, _ path: String, _ uri: String) async -> Data? {
        guard let access = await access() else { return nil }
        var address = URLComponents(string: "https://api.spotify.com/v1/me/library\(path)")!
        address.queryItems = [.init(name: "uris", value: uri)]
        var request = URLRequest(url: address.url!)
        request.httpMethod = method
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else { return nil }
        os_log("%{public}@", "SpotifyQueue: library \(method)\(path) answered \(http.statusCode)")
        return http.statusCode == 200 ? data : nil
    }

    /// Spotify's own name for the playing song, read from the Spotify app on this Mac.
    private static func playingURI() async -> String? {
        let script = "if application \"Spotify\" is running then tell application \"Spotify\" to return id of current track"
        let uri = try? await AppleScriptHelper.execute(script)?.stringValue
        return likeable(uri) ? uri : nil
    }

    /// Only songs and podcast episodes can be saved: not adverts, and not files that live only on this Mac.
    static func likeable(_ uri: String?) -> Bool {
        uri?.hasPrefix("spotify:track:") == true || uri?.hasPrefix("spotify:episode:") == true
    }

    static func challenge(for verifier: String) -> String {
        base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    /// Checks the two pieces that must match Spotify exactly: the sign-in proof (against the example in the PKCE standard,
    /// RFC 7636 appendix B) and reading a queue answer. Runs with `-debugNextSongs YES`.
    static func selfCheck() -> Bool {
        let answer = Data(#"{"currently_playing":null,"queue":[{"name":"One","artists":[{"name":"A"},{"name":"B"}],"album":{"images":[{"url":"https://x/640"},{"url":"https://x/64"}]}},{"name":"Episode","show":{"name":"Show"},"images":[{"url":"https://x/e"}]},{"name":"Three"},{"name":"Four"}]}"#.utf8)
        guard let songs = songs(in: answer) else { return false }
        return challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
            && songs.map(\.title) == ["One", "Episode", "Three"] && songs.map(\.artist) == ["A, B", "Show", ""]
            && songs.map(\.art?.absoluteString) == ["https://x/64", "https://x/e", nil]
            && Self.songs(in: Data("{}".utf8)) == nil
            && likeable("spotify:track:x") && likeable("spotify:episode:x") && !likeable("spotify:ad:x") && !likeable("spotify:local:a:b:c:1") && !likeable(nil)
            // a sign-in saved before the heart button has no "scope": it must still be read, and count as "may not like"
            && (try? JSONDecoder().decode(Tokens.self, from: Data(#"{"access":"a","refresh":"r","expires":0}"#.utf8))).map { $0.scope == nil } == true
    }

    /// A working pass for Spotify, renewed when it is about to run out. nil: no connection, or the sign-in is no longer accepted.
    private func access() async -> String? {
        guard var tokens = load() else { connected = false; return nil }
        if tokens.expires > Date().addingTimeInterval(60) { return tokens.access }
        let (reply, status) = await token(["grant_type": "refresh_token", "refresh_token": tokens.refresh])
        guard let reply else {
            if status == 400 || status == 401 { forget() }  // Spotify stops accepting a sign-in after 180 days, or when it is removed
            return nil
        }
        tokens = Tokens(access: reply.access_token, refresh: reply.refresh_token ?? tokens.refresh,
                        expires: Date().addingTimeInterval(reply.expires_in), scope: reply.scope ?? tokens.scope)
        save(tokens)
        return tokens.access
    }

    private func token(_ fields: [String: String]) async -> (reply: TokenReply?, status: Int) {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let all = fields.merging(["client_id": Defaults[.spotifyClientID].trimmingCharacters(in: .whitespacesAndNewlines)]) { mine, _ in mine }
        request.httpBody = all.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: plain) ?? "")" }.joined(separator: "&").data(using: .utf8)
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else { return (nil, 0) }
        return (http.statusCode == 200 ? try? JSONDecoder().decode(TokenReply.self, from: data) : nil, http.statusCode)
    }

    // MARK: Keeping the sign-in

    // shortcut: the sign-in is kept in a file inside the app's own sandbox folder, readable by this Mac account only,
    // not in the Keychain: this app is signed ad hoc, so the Keychain would ask for the Mac password after every rebuild.
    // Move it to the Keychain once the app has a real signing identity. It can read what is playing and queued,
    // and add or remove Liked Songs. Nothing else.
    private static let file = URL.applicationSupportDirectory.appending(path: "spotify-queue.json")

    private func load() -> Tokens? {
        (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode(Tokens.self, from: $0) }
    }

    private func save(_ tokens: Tokens) {
        do {
            try FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(tokens).write(to: Self.file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.file.path)
            connected = true
        } catch {
            problem = "Could not keep the Spotify sign-in on this Mac."
        }
    }

    private static func random(_ bytes: Int) -> String {
        base64url(Data((0..<bytes).map { _ in UInt8.random(in: .min ... .max) }))  // Swift's own generator is a secure one on the Mac
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - The glass panel

private struct NextSongsList: View {
    let state: NextUp

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Coming up").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.75))
            switch state {
            case .note(let line):
                Text(line).font(.system(size: 12)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            case .songs(let songs):
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    HStack(spacing: 10) {
                        AsyncImage(url: song.art) { $0.resizable().scaledToFill() } placeholder: {
                            ZStack {
                                Color.white.opacity(0.16)
                                Image(systemName: "music.note").font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
                            }
                        }
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 1) {
                            // wraps to a second line; a long title is never cut with "…"
                            Text(song.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            Text(index == 0 ? ["Up next", song.artist].filter { !$0.isEmpty }.joined(separator: " · ") : song.artist)
                                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 240, alignment: .leading)
        .shadow(color: .black.opacity(0.45), radius: 1.5, y: 0.5)  // keeps the white text readable when a bright window is behind the glass
    }
}

@MainActor
enum NextSongsPanel {
    private static let host = NSHostingView(rootView: NextSongsList(state: .note("")))

    // A see-through frosted-glass panel. It samples what is behind the window, which the newer "Liquid Glass" views do not do
    // reliably from a floating panel, and `.hudWindow` is the most see-through dark material that still keeps white text readable.
    private static let panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true  // look only: clicks and the pointer go straight through it
        panel.appearance = NSAppearance(named: .vibrantDark)
        let glass = NSVisualEffectView()
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.maskImage = rounded(14)
        panel.contentView = glass
        host.frame = glass.bounds
        host.autoresizingMask = [.width, .height]
        glass.addSubview(host)
        return panel
    }()

    /// `place` is the button's frame inside the notch window, as SwiftUI measures it (from the top-left corner).
    static func show(_ state: NextUp, under place: CGRect) {
        // the notch window the pointer is in: there is one per display
        guard let parent = NSApp.windows.first(where: { $0 is InterestingNotchSkyLightWindow && $0.frame.contains(NSEvent.mouseLocation) }),
              let content = parent.contentView else { return }
        host.rootView = NextSongsList(state: state)
        let size = host.fittingSize
        let button = parent.convertToScreen(content.convert(place, to: nil))
        // centred under the button, starting just below the notch's bottom edge
        panel.setFrame(NSRect(x: button.midX - size.width / 2, y: button.minY - 16 - size.height, width: size.width, height: size.height), display: true)
        panel.level = parent.level
        if panel.parent !== parent {
            panel.parent?.removeChildWindow(panel)
            parent.addChildWindow(panel, ordered: .above)  // follows the notch and stays in front of it
        }
        panel.orderFront(nil)
        panel.invalidateShadow()
        if SpotifyQueue.sampling { os_log("%{public}@", "NextSongsPanel shown at \(NSStringFromRect(panel.frame)), button at \(NSStringFromRect(button)), visible=\(panel.isVisible)") }
    }

    static func hide() {
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    /// A stretchable rounded-rectangle mask: the supported way to round a behind-window glass view.
    private static func rounded(_ radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// Put on the next-song button. Resting the pointer there shows the coming songs; moving away hides them.
struct NextSongsPeek: ViewModifier {
    @ObservedObject private var music = MusicManager.shared
    @State private var place = CGRect.zero  // where the button is inside the notch window
    @State private var watching: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            // Measured with SwiftUI only: the music controls are flattened into one picture (drawingGroup),
            // and an AppKit view placed in there is drawn as a yellow "not allowed" sign.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
            .onHover { inside in
                watching?.cancel()
                guard inside, music.bundleIdentifier == "com.spotify.client" || SpotifyQueue.sampling else { return NextSongsPanel.hide() }
                watching = Task {
                    try? await Task.sleep(nanoseconds: 250_000_000)  // a short rest, so passing over the button shows nothing
                    while !Task.isCancelled {
                        let state = await SpotifyQueue.shared.upcoming()
                        if Task.isCancelled { return }
                        NextSongsPanel.show(state, under: place)
                        try? await Task.sleep(nanoseconds: 2_000_000_000)  // while resting there, keep up with skips and new songs
                    }
                }
            }
            .onDisappear {
                watching?.cancel()
                NextSongsPanel.hide()
            }
    }
}

// MARK: - Settings

struct SpotifyQueueSettings: View {
    @Default(.spotifyClientID) private var clientID
    @ObservedObject private var queue = SpotifyQueue.shared

    var body: some View {
        Section {
            if queue.connected {
                HStack {
                    Label("Connected to Spotify", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    Spacer()
                    Button("Disconnect") { queue.forget() }
                }
            } else {
                TextField("Spotify Client ID", text: $clientID)
                HStack {
                    Text("Redirect address")
                    Spacer()
                    Text(SpotifyQueue.redirect).font(.caption.monospaced()).textSelection(.enabled)
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(SpotifyQueue.redirect, forType: .string)
                    }
                }
                HStack {
                    Button("Connect Spotify") { queue.connect() }
                    Link("Open Spotify's developer dashboard", destination: URL(string: "https://developer.spotify.com/dashboard")!).font(.caption)
                }
                if !queue.problem.isEmpty { Text(queue.problem).font(.caption).foregroundStyle(.red) }
            }
        } header: {
            Text("What's next (Spotify)")
        } footer: {
            Text("Rest the pointer on the next-song button to see the coming songs. Spotify only shares its queue after a sign-in: make an app in Spotify's developer dashboard, add the redirect address above to it, paste its Client ID here, then connect. Spotify asks for a Premium account for this. The same sign-in lets the heart button add the playing song to your Liked Songs.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

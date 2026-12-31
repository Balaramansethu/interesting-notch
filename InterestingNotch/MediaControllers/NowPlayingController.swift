//
//  NowPlayingController.swift
//  InterestingNotch
//
//  Created by Alexander on 2025-03-29.
//

import AppKit
import Combine
import Defaults
import Foundation
import os

final class NowPlayingController: ObservableObject, MediaControllerProtocol {
    // Stub for now to conform with ControllerProtocol
    func updatePlaybackInfo() async {}

    // MARK: - Properties
    @Published private(set) var playbackState: PlaybackState = .init(
        bundleIdentifier: "com.apple.Music"
    )

    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> {
        $playbackState.eraseToAnyPublisher()
    }

    var supportsVolumeControl: Bool {
        let bundleID = playbackState.bundleIdentifier
        return bundleID == "com.apple.Music" || bundleID == "com.spotify.client"
    }

    var supportsFavorite: Bool {
        let bundleID = playbackState.bundleIdentifier
        return bundleID == "com.apple.Music"
    }

    func setFavorite(_ favorite: Bool) async {
        let bundleID = playbackState.bundleIdentifier
        
        if bundleID == "com.apple.Music" {
            let script = """
            tell application "Music"
                try
                    set favorited of current track to \(favorite ? "true" : "false")
                end try
            end tell
            """
            try? await AppleScriptHelper.executeVoid(script)
        }
        
        // Update the favorite state locally and fetch updated info
        try? await Task.sleep(for: .milliseconds(150))
        await updatePlaybackInfo()
    }

    private var lastMusicItem:
        (title: String, artist: String, album: String, duration: TimeInterval, artworkData: Data?)?

    // MARK: - Media Remote Functions
    private let mediaRemoteBundle: CFBundle
    private let MRMediaRemoteSendCommandFunction: @convention(c) (Int, AnyObject?) -> Void
    private let MRMediaRemoteSetElapsedTimeFunction: @convention(c) (Double) -> Void
    private let MRMediaRemoteSetShuffleModeFunction: @convention(c) (Int) -> Void
    private let MRMediaRemoteSetRepeatModeFunction: @convention(c) (Int) -> Void

    private var process: Process?
    private var pipeHandler: JSONLinesPipeHandler?
    private var streamTask: Task<Void, Never>?

    // MARK: - Initialization
    init?() {
        guard
            let bundle = CFBundleCreate(
                kCFAllocatorDefault,
                NSURL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework")),
            let MRMediaRemoteSendCommandPointer = CFBundleGetFunctionPointerForName(
                bundle, "MRMediaRemoteSendCommand" as CFString),
            let MRMediaRemoteSetElapsedTimePointer = CFBundleGetFunctionPointerForName(
                bundle, "MRMediaRemoteSetElapsedTime" as CFString),
            let MRMediaRemoteSetShuffleModePointer = CFBundleGetFunctionPointerForName(
                bundle, "MRMediaRemoteSetShuffleMode" as CFString),
            let MRMediaRemoteSetRepeatModePointer = CFBundleGetFunctionPointerForName(
                bundle, "MRMediaRemoteSetRepeatMode" as CFString)
            
        else { return nil }

        mediaRemoteBundle = bundle
        MRMediaRemoteSendCommandFunction = unsafeBitCast(
            MRMediaRemoteSendCommandPointer, to: (@convention(c) (Int, AnyObject?) -> Void).self)
        MRMediaRemoteSetElapsedTimeFunction = unsafeBitCast(
            MRMediaRemoteSetElapsedTimePointer, to: (@convention(c) (Double) -> Void).self)
        MRMediaRemoteSetShuffleModeFunction = unsafeBitCast(
            MRMediaRemoteSetShuffleModePointer, to: (@convention(c) (Int) -> Void).self)
        MRMediaRemoteSetRepeatModeFunction = unsafeBitCast(
            MRMediaRemoteSetRepeatModePointer, to: (@convention(c) (Int) -> Void).self)

        Task { await setupNowPlayingObserver() }
    }

    deinit {
        streamTask?.cancel()
        
        if let pipeHandler = self.pipeHandler {
            Task { await pipeHandler.close()
            }
        }
        
        if let process = self.process {
            if process.isRunning {
                process.terminate()
                process.waitUntilExit()
            }
        }

        self.process = nil
        self.pipeHandler = nil
    }

    // MARK: - Protocol Implementation
    func play() async {
        MRMediaRemoteSendCommandFunction(0, nil)
    }

    func pause() async {
        MRMediaRemoteSendCommandFunction(1, nil)
    }

    func togglePlay() async {
        MRMediaRemoteSendCommandFunction(2, nil)
    }

    func nextTrack() async {
        MRMediaRemoteSendCommandFunction(4, nil)
    }

    func previousTrack() async {
        MRMediaRemoteSendCommandFunction(5, nil)
    }

    func seek(to time: Double) async {
        MRMediaRemoteSetElapsedTimeFunction(time)
    }

    func isActive() -> Bool {
        return true
    }
    
    func toggleShuffle() async {
        // MRMediaRemoteSendCommandFunction(6, nil)
        MRMediaRemoteSetShuffleModeFunction(playbackState.isShuffled ? 1 : 3)
        playbackState.isShuffled.toggle()
    }
    
    func toggleRepeat() async {
        // MRMediaRemoteSendCommandFunction(7, nil)
        let newRepeatMode = (playbackState.repeatMode == .off) ? 3 : (playbackState.repeatMode.rawValue - 1)
        playbackState.repeatMode = RepeatMode(rawValue: newRepeatMode) ?? .off
        MRMediaRemoteSetRepeatModeFunction(newRepeatMode)
    }
    
    func setVolume(_ level: Double) async {
        // MediaRemote framework doesn't provide direct volume control for the active audio session
        // As a workaround, try to control the currently active music app directly
        let clampedLevel = max(0.0, min(1.0, level))
        let volumePercentage = Int(clampedLevel * 100)
        
        let bundleID = playbackState.bundleIdentifier
        if !bundleID.isEmpty {
            if bundleID == "com.apple.Music" {
                let script = "tell application \"Music\" to set sound volume to \(volumePercentage)"
                try? await AppleScriptHelper.executeVoid(script)
            } else if bundleID == "com.spotify.client" {
                let script = "tell application \"Spotify\" to set sound volume to \(volumePercentage)"
                try? await AppleScriptHelper.executeVoid(script)
            }
        }
        
        playbackState.volume = clampedLevel
    }
    
    // MARK: - Setup Methods
    private func setupNowPlayingObserver() async {
        let process = Process()
        guard
            let scriptURL = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl"),
            let frameworkPath = Bundle.main.privateFrameworksPath?.appending("/MediaRemoteAdapter.framework")
        else {
            assertionFailure("Could not find mediaremote-adapter.pl script or framework path")
            return
        }
        
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [scriptURL.path, frameworkPath, "stream"]
        
        let pipeHandler = JSONLinesPipeHandler()
        process.standardOutput = await pipeHandler.getPipe()
        
        self.process = process
        self.pipeHandler = pipeHandler

        do {
            try process.run()
            streamTask = Task { [weak self] in
                await self?.processJSONStream()
            }
        } catch {
            assertionFailure("Failed to launch mediaremote-adapter.pl: \(error)")
        }
    }

    // MARK: - Async Stream Processing
    private func processJSONStream() async {
        guard let pipeHandler = self.pipeHandler else { return }
        
        await pipeHandler.readJSONLines(as: NowPlayingUpdate.self) { [weak self] update in
            await self?.handleAdapterUpdate(update)
        }
    }

    // MARK: - Update Methods
    private func handleAdapterUpdate(_ update: NowPlayingUpdate) async {
        let payload = update.payload
        let diff = update.diff ?? false

        var newPlaybackState = PlaybackState(bundleIdentifier: playbackState.bundleIdentifier)
        
        newPlaybackState.title = payload.title ?? (diff ? self.playbackState.title : "")
        newPlaybackState.artist = payload.artist ?? (diff ? self.playbackState.artist : "")
        newPlaybackState.album = payload.album ?? (diff ? self.playbackState.album : "")
        newPlaybackState.duration = payload.duration ?? (diff ? self.playbackState.duration : 0)
        
        if let elapsedTime = payload.elapsedTime {
            newPlaybackState.currentTime = elapsedTime
        } else if diff {
            if payload.playing == false {
                let timeSinceLastUpdate = Date().timeIntervalSince(self.playbackState.lastUpdated)
                newPlaybackState.currentTime = self.playbackState.currentTime + (self.playbackState.playbackRate * timeSinceLastUpdate)
            } else {
                newPlaybackState.currentTime = self.playbackState.currentTime
            }
        } else {
            newPlaybackState.currentTime = 0
        }

        
        if let shuffleMode = payload.shuffleMode {
            newPlaybackState.isShuffled = shuffleMode != 1
        } else if !diff {
            newPlaybackState.isShuffled = false
        } else {
            newPlaybackState.isShuffled = self.playbackState.isShuffled
        }
        if let repeatModeValue = payload.repeatMode {
            newPlaybackState.repeatMode = RepeatMode(rawValue: repeatModeValue) ?? .off
        } else if !diff {
            newPlaybackState.repeatMode = .off
        } else {
            newPlaybackState.repeatMode = self.playbackState.repeatMode
        }

        if let artworkDataString = payload.artworkData {
            newPlaybackState.artwork = Data(
                base64Encoded: artworkDataString.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        } else if !diff {
            newPlaybackState.artwork = nil
        }

        if let dateString = payload.timestamp,
           let date = ISO8601DateFormatter().date(from: dateString) {
            newPlaybackState.lastUpdated = date
        } else if !diff {
            newPlaybackState.lastUpdated = Date()
        } else {
            newPlaybackState.lastUpdated = self.playbackState.lastUpdated
        }

        newPlaybackState.playbackRate = payload.playbackRate ?? (diff ? self.playbackState.playbackRate : 1.0)
        newPlaybackState.isPlaying = payload.playing ?? (diff ? self.playbackState.isPlaying : false)
        newPlaybackState.bundleIdentifier = (
            payload.parentApplicationBundleIdentifier ??
            payload.bundleIdentifier ??
            (diff ? self.playbackState.bundleIdentifier : "")
        )
        
        newPlaybackState.volume = payload.volume ?? (diff ? self.playbackState.volume : 0.5)
        
        self.playbackState = newPlaybackState
        
        // Fetch favorite state for supported apps asynchronously
        await fetchFavoriteStateIfSupported()
    }
    
    private func fetchFavoriteStateIfSupported() async {
        let bundleID = playbackState.bundleIdentifier
        
        if bundleID == "com.apple.Music" {
            let script = """
            tell application "Music"
                try
                    return favorited of current track
                on error
                    return false
                end try
            end tell
            """
            if let result = try? await AppleScriptHelper.execute(script) {
                var updated = self.playbackState
                updated.isFavorite = result.booleanValue
                self.playbackState = updated
            }
        }
    }
    
}

struct NowPlayingUpdate: Codable {
    let payload: NowPlayingPayload
    let diff: Bool?
}

struct NowPlayingPayload: Codable {
    let title: String?
    let artist: String?
    let album: String?
    let duration: Double?
    let elapsedTime: Double?
    let shuffleMode: Int?
    let repeatMode: Int?
    let artworkData: String?
    let timestamp: String?
    let playbackRate: Double?
    let playing: Bool?
    let parentApplicationBundleIdentifier: String?
    let bundleIdentifier: String?
    let volume: Double?
}

actor JSONLinesPipeHandler {
    private let pipe: Pipe
    private let fileHandle: FileHandle
    private var buffer = ""
    
    init() {
        self.pipe = Pipe()
        self.fileHandle = pipe.fileHandleForReading
    }
    
    func getPipe() -> Pipe {
        return pipe
    }
    
    func readJSONLines<T: Decodable>(as type: T.Type, onLine: @escaping (T) async -> Void) async {
        do {
            try await self.processLines(as: type) { decodedObject in
                await onLine(decodedObject)
            }
        } catch {
            print("Error processing JSON stream: \(error)")
        }
    }
    
    private func processLines<T: Decodable>(as type: T.Type, onLine: @escaping (T) async -> Void) async throws {
        while true {
            let data = try await readData()
            guard !data.isEmpty else { break }
            
            if let chunk = String(data: data, encoding: .utf8) {
                buffer.append(chunk)
                
                while let range = buffer.range(of: "\n") {
                    let line = String(buffer[..<range.lowerBound])
                    buffer = String(buffer[range.upperBound...])
                    
                    if !line.isEmpty {
                        await processJSONLine(line, as: type, onLine: onLine)
                    }
                }
            }
        }
    }
    
    private func processJSONLine<T: Decodable>(_ line: String, as type: T.Type, onLine: @escaping (T) async -> Void) async {
        guard let data = line.data(using: .utf8) else {
            return
        }
        do {
            let decodedObject = try JSONDecoder().decode(T.self, from: data)
            await onLine(decodedObject)
        } catch {
            // Ignore lines that can't be decoded
        }
    }
    
    private func readData() async throws -> Data {
        return try await withCheckedThrowingContinuation { continuation in
            
            fileHandle.readabilityHandler = { handle in
                let data = handle.availableData
                handle.readabilityHandler = nil
                continuation.resume(returning: data)
            }
        }
    }
    
    func close() async {
        do {
            fileHandle.readabilityHandler = nil
            try fileHandle.close()
            try pipe.fileHandleForWriting.close()
        } catch {
            print("Error closing pipe handler: \(error)")
        }
    }
}

// MARK: - Custom build: Now Playing with Spotify fallback
// Why: on newer macOS the system now-playing feed can return nothing even while Spotify plays.


final class NowPlayingSpotifyFallbackController: MediaControllerProtocol {
    private let system: NowPlayingController? = NowPlayingController()  // nil if the system feed can't start
    private let spotify = SpotifyController()
    private var usingSpotify = false
    private var cancellable: AnyCancellable?
    // Custom: the heart on Spotify. Spotify's Mac app can't like a song or say if it is liked, so its web service is asked.
    private let spotifyLike = CurrentValueSubject<(song: String, liked: Bool), Never>(("", false))
    private var askedFor = ""  // the song whose like was last asked for, so Spotify is asked once per song
    private var asks = 0       // counts the questions, to tell the newest one from a late one
    private var onSpotify: Bool { state.bundleIdentifier == "com.spotify.client" }

    @Published private var state = PlaybackState(bundleIdentifier: "com.apple.Music")

    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> { $state.eraseToAnyPublisher() }

    private var current: any MediaControllerProtocol { if usingSpotify { return spotify }; return system ?? spotify }

    var supportsVolumeControl: Bool { current.supportsVolumeControl }
    var supportsFavorite: Bool { onSpotify ? !Defaults[.spotifyClientID].isEmpty : current.supportsFavorite }

    init() {
        let systemStates = system?.playbackStatePublisher ?? Just(PlaybackState(bundleIdentifier: "")).eraseToAnyPublisher()
        cancellable = Publishers.CombineLatest4(systemStates, spotify.playbackStatePublisher, BrowserMedia.shared.info, spotifyLike)
            .sink { [weak self] sys, spot, watching, like in
                guard let self else { return }
                self.usingSpotify = Self.pickSpotify(systemPlaying: sys.isPlaying, spotifyPlaying: spot.isPlaying, wasSpotify: self.usingSpotify)
                var next = (self.usingSpotify || self.system == nil) ? spot : sys
                // Streaming in a browser: show the series and episode instead of the browser's own name and icon.
                // Not while some other app (say Apple Music) is the one actually playing.
                let otherAppPlaying = sys.isPlaying && !sys.bundleIdentifier.isEmpty && !BrowserMedia.browserIDs.contains(sys.bundleIdentifier)
                if !self.usingSpotify, !otherAppPlaying, let watching {
                    next.bundleIdentifier = watching.browser
                    next.title = watching.title
                    next.artist = watching.detail
                    next.album = ""
                    next.isPlaying = sys.isPlaying || watching.playing
                    if let art = watching.artwork { next.artwork = art }
                }
                if next.bundleIdentifier == "com.spotify.client" {
                    let song = next.title + "\n" + next.artist
                    next.isFavorite = like.song == song && like.liked  // an answer for an earlier song does not count
                    if song != self.askedFor { self.askSpotifyLike(song) }
                }
                self.state = next
            }
    }

    private func askSpotifyLike(_ song: String) {
        askedFor = song
        asks += 1
        let mine = asks
        Task { [weak self] in
            let liked = await SpotifyQueue.shared.playingIsLiked()
            // At a song change the title can flip old-new-old-new within a second, and each flip asks. Only the newest
            // question counts: a late answer to an older one would empty the heart of a song that is liked.
            guard let self, mine == self.asks else { return }
            os_log("%{public}@", "Heart: Spotify says liked=\(liked) (question \(mine))")
            self.spotifyLike.send((self.askedFor, liked))
        }
    }

    /// System feed wins while it plays; Spotify takes over when only it plays; otherwise keep the last source.
    static func pickSpotify(systemPlaying: Bool, spotifyPlaying: Bool, wasSpotify: Bool) -> Bool {
        if systemPlaying { return false }
        if spotifyPlaying { return true }
        return wasSpotify
    }

    func setFavorite(_ favorite: Bool) async {
        guard onSpotify else { return await current.setFavorite(favorite) }
        await SpotifyQueue.shared.like(favorite)
        askSpotifyLike(askedFor)
    }
    func play() async { await current.play() }
    func pause() async { await current.pause() }
    func seek(to time: Double) async { await current.seek(to: time) }
    func nextTrack() async { await current.nextTrack() }
    func previousTrack() async { await current.previousTrack() }
    func togglePlay() async { await current.togglePlay() }
    func toggleShuffle() async { await current.toggleShuffle() }
    func toggleRepeat() async { await current.toggleRepeat() }
    func setVolume(_ level: Double) async { await current.setVolume(level) }
    func isActive() -> Bool { current.isActive() }
    func updatePlaybackInfo() async {
        await system?.updatePlaybackInfo()
        if spotify.isActive() { await spotify.updatePlaybackInfo() }
    }
}

// MARK: - Custom build: what you're watching in a browser (Netflix, Prime Video, JioHotstar, YouTube, ...)

// BEGIN watch-parse
struct WatchInfo: Equatable {
    var browser: String        // bundle id of the browser showing it
    var title: String          // series, film or video name
    var detail: String         // "Netflix · S1 E3 · Episode name"
    var artworkURL: String?
    var artwork: Data?
    var playing: Bool

    static let platforms: [(host: String, name: String)] = [
        ("netflix.com", "Netflix"), ("hotstar.com", "JioHotstar"), ("primevideo.com", "Prime Video"), ("amazon.", "Prime Video"),
        ("youtube.com", "YouTube"), ("sonyliv.com", "SonyLIV"), ("zee5.com", "ZEE5"), ("aha.video", "aha"), ("sunnxt.com", "Sun NXT"),
        ("disneyplus.com", "Disney+"), ("max.com", "Max"), ("hulu.com", "Hulu"), ("tv.apple.com", "Apple TV"), ("jiocinema.com", "JioCinema"),
        ("mxplayer.in", "MX Player"), ("crunchyroll.com", "Crunchyroll"),
    ]

    static func platform(for url: String) -> String? { platforms.first { url.contains($0.host) }?.name }

    /// "Season 2, Ep. 5 The Name" or "S2:E5 The Name" -> ("S2 E5", "The Name"). Nil if there is no season and episode in it.
    static func seasonEpisode(in text: String) -> (tag: String, rest: String)? {
        let pattern = #"S(?:eason)?\s*(\d+)\s*[,:·\-\s]*\s*E(?:p(?:isode)?)?\.?\s*(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let s = Range(match.range(at: 1), in: text), let e = Range(match.range(at: 2), in: text), let whole = Range(match.range, in: text)
        else { return nil }
        let rest = (text[..<whole.lowerBound] + " " + text[whole.upperBound...])
            .trimmingCharacters(in: CharacterSet(charactersIn: " -–—:·|,").union(.whitespacesAndNewlines))
        return ("S\(text[s]) E\(text[e])", rest)
    }

    /// "E16 RAM" -> ("E16", "RAM"), for pages that show an episode number with no season.
    static func episodeOnly(in text: String) -> (tag: String, rest: String)? {
        guard let regex = try? NSRegularExpression(pattern: #"^E(?:p(?:isode)?)?\.?\s*(\d+)\b\s*(.*)$"#, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let n = Range(match.range(at: 1), in: text), let rest = Range(match.range(at: 2), in: text) else { return nil }
        return ("E\(text[n])", String(text[rest]).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Strips the site's own wrapping from a tab title: "(3) Some Video - YouTube" -> "Some Video".
    static func cleanTabTitle(_ title: String, platform: String) -> String {
        var t = title.replacingOccurrences(of: #"^\(\d+\)\s*"#, with: "", options: .regularExpression)
        for junk in [" - YouTube", " | Netflix", " - Netflix", "Prime Video: ", "Watch ", " | Prime Video", " - Prime Video", " on JioHotstar", " | JioHotstar", " - JioHotstar", " | \(platform)", " - \(platform)"] {
            t = t.replacingOccurrences(of: junk, with: "")
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `page` is what the in-page reader returned (may be empty when the browser won't let us look inside the page).
    static func parse(browser: String, url: String, tabTitle: String, page: [String: Any]) -> WatchInfo? {
        guard let platform = platform(for: url) else { return nil }
        func s(_ key: String) -> String { ((page[key] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        var title = "", bits = [platform]
        if !s("show").isEmpty {
            title = s("show")
            if !s("season").isEmpty && !s("episode").isEmpty {
                bits.append("S\(s("season")) E\(s("episode"))")
                if !s("episodeName").isEmpty { bits.append(s("episodeName")) }
            } else if let found = seasonEpisode(in: s("sub")) {
                bits.append(found.tag)
                if !found.rest.isEmpty { bits.append(found.rest) }
            } else if let found = episodeOnly(in: s("sub")) {
                bits.append(found.tag)
                if !found.rest.isEmpty { bits.append(found.rest) }
            } else if !s("sub").isEmpty {
                bits.append(s("sub"))
            }
        } else {
            let raw = s("mt").isEmpty ? cleanTabTitle(tabTitle, platform: platform) : s("mt")
            if let found = seasonEpisode(in: raw) {
                title = found.rest.isEmpty ? raw : found.rest
                bits.append(found.tag)
            } else {
                title = raw
            }
            if !s("ma").isEmpty && s("ma") != platform { bits.append(s("ma")) }
        }
        if title.isEmpty || title == platform { return nil }  // nothing useful: the page only said its own name
        return WatchInfo(browser: browser, title: title, detail: bits.joined(separator: " · "),
                         artworkURL: s("art").isEmpty ? nil : s("art"), artwork: nil, playing: (page["playing"] as? Bool) ?? true)
    }
}
// END watch-parse

/// Asks the running browsers which streaming tab is in front and what it is playing.
final class BrowserMedia: @unchecked Sendable {
    static let shared = BrowserMedia()
    let info = CurrentValueSubject<WatchInfo?, Never>(nil)

    static let browserIDs: Set<String> = ["com.google.Chrome", "com.microsoft.edgemac", "com.apple.Safari"]
    private static let browsers: [(id: String, name: String, safari: Bool)] = [
        ("com.google.Chrome", "Google Chrome", false), ("com.microsoft.edgemac", "Microsoft Edge", false), ("com.apple.Safari", "Safari", true),
    ]
    private var lastGood: [String: WatchInfo] = [:]   // by tab URL: Netflix hides its title when the controls fade
    private var artCache: [String: Data] = [:]
    private var blockedUntil: [String: Date] = [:]   // browsers that refused us; don't nag

    /// Runs inside the page. Single quotes only and no backslashes, so it can sit inside an AppleScript string.
    private static let reader = [
        "(function(){var o={};",
        "try{o.playing=Array.prototype.some.call(document.querySelectorAll('video'),function(v){return !v.paused&&!v.ended})}catch(e){}",
        "try{var m=navigator.mediaSession&&navigator.mediaSession.metadata;if(m){o.mt=m.title;o.ma=m.artist;if(m.artwork&&m.artwork.length){o.art=m.artwork[m.artwork.length-1].src}}}catch(e){}",
        // Netflix: only its own player knows the season. Browser scripts run sealed off from the page's data, so a
        // one-line script is run in the page itself and leaves its answer on the page for us to read.
        "try{if(location.host.indexOf('netflix')>=0){var sc=document.createElement('script');sc.textContent='(function(){var k=[];try{var app=netflix.appContext.state.playerApp;var api=app.getAPI().videoPlayer;var p=api.getVideoPlayerBySessionId(api.getAllPlayerSessionIds()[0]);var id=p.getMovieId();var vm=app.getState().videoPlayer.videoMetadata[id];k=Object.keys(vm||{}).map(function(x){return [x].concat(Object.keys(vm[x]&&typeof vm[x]==typeof {}?vm[x]:{}).slice(0,14)).join()});var md=(vm._metadataObject||vm._metadata).video;var r={show:md.title};var a=md.artwork||md.boxart;if(a&&a.length){r.art=a[0].url}(md.seasons||[]).forEach(function(se){(se.episodes||[]).forEach(function(ep){if(ep.id==id||ep.episodeId==id){r.season=String(se.seq);r.episode=String(ep.seq);r.episodeName=ep.title}})});document.documentElement.dataset.notch=JSON.stringify(r)}catch(e){document.documentElement.dataset.notch=JSON.stringify({err:String(e),keys:k})}})()';document.documentElement.appendChild(sc);sc.remove();var d=document.documentElement.dataset.notch;if(d){var r=JSON.parse(d);if(r.show){o.show=r.show;o.season=r.season;o.episode=r.episode;o.episodeName=r.episodeName;if(r.art){o.art=r.art}}else{o.nfErr=r.err;o.nfKeys=r.keys}}else{o.nfErr='page script blocked'}}}catch(e){o.nfErr=String(e)}",
        // Netflix fallback: the title shown with the player controls.
        "try{if(!o.show){var t=document.querySelector('[data-uia=video-title]');if(t){var k=t.children;if(k.length){o.show=k[0].textContent;o.sub=Array.prototype.slice.call(k,1).map(function(x){return x.textContent}).join(' ')}else{o.show=t.textContent}}}}catch(e){}",
        // Prime Video.
        "try{if(!o.show){var pt=document.querySelector('.atvwebplayersdk-title-text');if(pt&&pt.textContent){o.show=pt.textContent;var ps=document.querySelector('.atvwebplayersdk-subtitle-text');if(ps){o.sub=ps.textContent}}}}catch(e){}",
        "return JSON.stringify(o)})()",
    ].joined()

    private init() {
        Task.detached { [weak self] in
            while !Task.isCancelled {
                await self?.poll()
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    private func script(for browser: (id: String, name: String, safari: Bool)) -> String {
        let hosts = WatchInfo.platforms.map { "u contains \"\($0.host)\"" }.joined(separator: " or ")
        let tab = browser.safari ? "current tab of w" : "active tab of w"
        let run = browser.safari ? "do JavaScript \"\(Self.reader)\" in t" : "execute t javascript \"\(Self.reader)\""
        return """
        tell application "\(browser.name)"
          repeat with w in windows
            try
              set t to \(tab)
              set u to URL of t
              if \(hosts) then
                set j to ""
                try
                  set j to (\(run))
                end try
                return u & linefeed & (\(browser.safari ? "name" : "title") of t) & linefeed & j
              end if
            end try
          end repeat
          return ""
        end tell
        """
    }

    private func poll() async {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var found: WatchInfo?
        for browser in Self.browsers where running.contains(browser.id) && (blockedUntil[browser.id] ?? .distantPast) < Date() {
            guard let reply = try? await AppleScriptHelper.execute(script(for: browser))?.stringValue else {
                blockedUntil[browser.id] = Date().addingTimeInterval(300)  // not allowed, or the browser is busy
                continue
            }
            let lines = reply.components(separatedBy: "\n")
            guard lines.count >= 2 else { continue }
            let page = (lines.count > 2 ? lines[2].data(using: .utf8) : nil).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            if UserDefaults.standard.bool(forKey: "debugBrain") { os_log("%{public}@", "BrowserMedia \(browser.name) | \(lines[1]) | \(lines.count > 2 ? lines[2] : "(no page access)")") }
            if var info = WatchInfo.parse(browser: browser.id, url: lines[0], tabTitle: lines[1], page: page) {
                if let art = info.artworkURL { info.artwork = await artwork(art) }
                lastGood[lines[0]] = info
                found = info
            } else if var kept = lastGood[lines[0]] {
                kept.playing = (page["playing"] as? Bool) ?? kept.playing
                found = kept
            }
            if found != nil { break }
        }
        if found != info.value { info.send(found) }
    }

    private func artwork(_ address: String) async -> Data? {
        if let cached = artCache[address] { return cached }
        guard let url = URL(string: address), url.scheme == "https", let (data, _) = try? await URLSession.shared.data(from: url), NSImage(data: data) != nil else { return nil }
        if artCache.count > 20 { artCache.removeAll() }
        artCache[address] = data
        return data
    }
}

//  DancePicker.swift
//  Chooses what the dancer does next, so that it keeps feeling fresh through a whole album. Pure logic with a seed, so it can be
//  tested: memoji-3d-lab/picker_test.sh plays half an hour of made-up music through it.
import CoreGraphics
import Foundation

/// A small repeatable random generator (SplitMix64).
struct DanceRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// One phrase: a move, and how it is danced this time.
struct DancePhrase {
    var move: DanceMove
    var arms: DanceMove?          // arms borrowed from another move, over this one's footwork
    var mirror = false
    var size: CGFloat = 1         // how big the steps are
    var swing: CGFloat = 0        // timing feel: above 0 lands early and hangs, below 0 comes in late
    var turn: CGFloat = 0         // which way it faces, degrees
    var spot: CGFloat = 0         // where on the floor it dances
    var beats: CGFloat = 8
    var isAccent = false

    /// Tells two phrases apart by what an onlooker would notice.
    var look: String { "\(move.name)|\(arms?.name ?? "-")|\(mirror)|\(Int(turn))|\(Int((spot * 100).rounded()))|\(size < 0.95 ? "small" : size > 1.05 ? "big" : "normal")" }

    func pose(at beat: CGFloat) -> DancePose {
        let whole = beat.rounded(.down), part = beat - whole
        let b = whole + part + swing * sin(part * .pi) * 0.5
        var pose = move.pose(at: b, mirror: mirror)
        if let arms {
            let other = arms.pose(at: b, mirror: mirror)
            (pose.shoulderL, pose.elbowL, pose.shoulderR, pose.elbowR) = (other.shoulderL, other.elbowL, other.shoulderR, other.elbowR)
            (pose.reachL, pose.reachR, pose.headTilt) = (other.reachL, other.reachR, other.headTilt)
        }
        pose.pelvisX = pose.pelvisX * size + spot
        pose.pelvisY *= size
        pose.lean *= size
        pose.twist *= size
        pose.footL = CGPoint(x: pose.footL.x * size + spot, y: pose.footL.y * size)
        pose.footR = CGPoint(x: pose.footR.x * size + spot, y: pose.footR.y * size)
        pose.turn += turn
        return pose
    }
}

struct DancePicker {
    private var random: DanceRandom
    private let moves: [DanceMove], accents: [DanceMove]
    private var bags: [Int: [DanceMove]] = [:]      // what is left to play, per loudness tier. Taken from the end
    private var played: [Int: [String]] = [:]       // order of play, per tier
    private var accentBag: [DanceMove] = []
    private var lastAccent = "", sinceAccent: CGFloat = 99

    init(seed: UInt64, moves: [DanceMove] = danceMoves, accents: [DanceMove] = danceAccents) {
        random = DanceRandom(state: seed)
        self.moves = moves
        self.accents = accents
    }

    var accentReady: Bool { sinceAccent >= 16 }

    static func tier(_ level: Double) -> Int { level < 0.2 ? 0 : level < 0.5 ? 1 : 2 }

    /// The next phrase for music this loud. `hit`: something big just happened (a jump in loudness, a new song).
    mutating func next(level: Double, hit: Bool = false) -> DancePhrase {
        if hit, accentReady {
            if accentBag.isEmpty { accentBag = accents.shuffled(using: &random); if accentBag.last?.name == lastAccent { accentBag.reverse() } }
            if let accent = accentBag.popLast() {
                lastAccent = accent.name
                sinceAccent = 0
                return DancePhrase(move: accent, mirror: Bool.random(using: &random), beats: accent.beats, isAccent: true)
            }
        }
        var tier = Self.tier(level)
        if Int.random(in: 0..<5, using: &random) == 0 { tier = max(0, min(2, tier + (Bool.random(using: &random) ? 1 : -1))) }  // now and then a neighbour
        let move = draw(tier)
        var phrase = DancePhrase(move: move, mirror: Bool.random(using: &random))

        // Long loops get the time they need. Short ones move on quickly, before the loop is noticed.
        let roll = Double.random(in: 0..<1, using: &random)
        phrase.beats = move.beats >= 8 ? (roll < 0.15 ? 16 : 8) : move.beats <= 2 ? 4 : (roll < (tier == 0 ? 0.3 : 0.55) ? 4 : 8)

        if move.mixes, Double.random(in: 0..<1, using: &random) < 0.45 {
            phrase.arms = moves.filter { $0.mixes && $0.name != move.name && abs($0.energy - move.energy) <= 1 && $0.beats <= max(4, move.beats) }.randomElement(using: &random)
        }
        phrase.size = .random(in: 0.88...1.12, using: &random)
        phrase.swing = .random(in: -0.12...0.2, using: &random)
        let spins = (move.keys.map(\.pose.turn).max() ?? 0) - (move.keys.map(\.pose.turn).min() ?? 0) > 100
        phrase.turn = spins ? 0 : [-28, -14, 0, 0, 14, 28].randomElement(using: &random) ?? 0
        let reach = (move.keys.map { abs($0.pose.pelvisX) }.max() ?? 0)
        phrase.spot = reach > 0.14 ? 0 : [-0.1, 0, 0.1].randomElement(using: &random) ?? 0       // moves that travel already use the floor
        sinceAccent += phrase.beats
        return phrase
    }

    /// Takes a move from the tier's bag. A move returns only after every other move in its tier has been used. A refilled bag keeps
    /// last round's order in thirds, each third shuffled, so a move is away for at least about two thirds of its tier.
    private mutating func draw(_ tier: Int) -> DanceMove {
        if bags[tier, default: []].isEmpty {
            var round = played[tier] ?? []
            if round.isEmpty { round = moves.filter { $0.energy == tier }.map(\.name).shuffled(using: &random) }
            let third = (round.count + 2) / 3
            let names = stride(from: 0, to: round.count, by: third).flatMap { round[$0..<min($0 + third, round.count)].shuffled(using: &random) }
            bags[tier] = names.reversed().compactMap { name in moves.first { $0.name == name } }   // taken from the end
            played[tier] = []
        }
        let move = bags[tier]?.popLast() ?? moves[0]
        played[tier, default: []].append(move.name)
        return move
    }
}

extension MDDancePose {
    init(_ p: DancePose) {
        self.init(pelvisX: Float(p.pelvisX), pelvisY: Float(p.pelvisY), lean: Float(p.lean), headTilt: Float(p.headTilt),
                  shoulderL: Float(p.shoulderL), elbowL: Float(p.elbowL), shoulderR: Float(p.shoulderR), elbowR: Float(p.elbowR),
                  footLX: Float(p.footL.x), footLY: Float(p.footL.y), footRX: Float(p.footR.x), footRY: Float(p.footR.y),
                  turn: Float(p.turn), twist: Float(p.twist), bow: Float(p.bow), reachL: Float(p.reachL), reachR: Float(p.reachR),
                  footLZ: Float(p.footLZ), footRZ: Float(p.footRZ))
    }
}

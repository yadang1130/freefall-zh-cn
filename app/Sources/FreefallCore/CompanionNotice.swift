import Foundation

/// What the companion says when something goes wrong, in two sizes: a plain
/// line that fits the 40-character overlay label, and the full reason for the
/// answer card. Pure, so every message is testable without a window.
public struct CompanionNotice: Equatable, Sendable {
    /// The overlay label's limit, in characters.
    public static let limit = 40

    /// At most `limit` characters, plain words, never cut mid-word.
    public let short: String
    /// Everything we know, for the answer card.
    public let full: String

    public init(short: String, full: String) {
        self.short = Self.fit(short)
        self.full = full
    }

    /// `text` on one line within `limit` characters: whole words, then "…".
    public static func fit(_ text: String, limit: Int = limit) -> String {
        let one = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        guard one.count > limit else { return one }
        var out = ""
        for word in one.split(separator: " ") {
            let next = out.isEmpty ? String(word) : out + " " + word
            if next.count > limit - 1 { break }
            out = next
        }
        if out.isEmpty { out = String(one.prefix(limit - 1)) }  // one long word
        while let last = out.last, ",;:-".contains(last) { out.removeLast() }
        return out + "…"
    }

    // MARK: - Errors from the brain (`error` events)

    /// A plain line for an `error` event. Short messages pass as they are;
    /// long ones get a plain summary by code, and the card keeps the message.
    public static func error(code: String, message: String) -> CompanionNotice {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if msg.count <= limit, !msg.isEmpty { return CompanionNotice(short: msg, full: withNextStep(msg, code: code)) }
        let lower = msg.lowercased()
        let short: String
        switch code {
        case "timeout":
            short = ffText("Took too long, so I stopped")
        case "stuck":
            short = ffText("Stuck on the same step, so I stopped")
        case "max_turns":
            short = ffText("Ran out of steps before finishing")
        case "unverified":
            short = ffText("Done, but I could not confirm it")
        case "instant":
            short = ffText("That command did not run")
        case "insert":
            short = ffText("Insert did not run")
        case "agent_acting":
            short = ffText("Another agent is acting")
        case "acting_lock":
            short = ffText("Cannot create the acting lock")
        case "audio", "audio_busy", "audio_empty":
            short = ffText("I could not hear that")
        case "capture_start":
            short = ffText("Screen capture stopped")
        default:
            short = modelProblem(lower)?.short ?? ffText("That did not work")
        }
        return CompanionNotice(short: short, full: withNextStep(msg.isEmpty ? short : msg, code: code))
    }

    /// The next step for each model failure, in the words the brain uses
    /// (providers/base.py `next_step`).
    static let keyStep = ffText("Re-enter the key in Settings > Models.")
    static let quotaStep = ffText("Wait a minute or pick another model.")
    static let slowStep = ffText("Try again, or pick a faster model.")
    static let networkStep = ffText("Check your connection or proxy, then try again.")

    static func modelProblem(_ lower: String) -> (short: String, step: String)? {
        if lower.contains("401") || lower.contains("403") || lower.contains("api key") || lower.contains("unauthorized") {
            return (ffText("The model refused the key"), keyStep)
        } else if lower.contains("429") || lower.contains("quota") || lower.contains("rate limit") {
            return (ffText("The model is busy or out of quota"), quotaStep)
        } else if lower.contains("timed out") || lower.contains("took longer") || lower.contains("timeout") {
            return (ffText("The model took too long"), slowStep)
        } else if lower.contains("connect") || lower.contains("network") || lower.contains("offline") {
            return (ffText("Could not reach the model"), networkStep)
        }
        return nil
    }

    /// The card says what to do next for a model failure, unless the brain
    /// already did (it leads its message with the step).
    static func withNextStep(_ full: String, code: String) -> String {
        let named = ["timeout", "stuck", "max_turns", "unverified", "instant", "insert", "agent_acting", "acting_lock",
                     "audio", "audio_busy", "audio_empty", "capture_start"]
        guard !named.contains(code), let step = modelProblem(full.lowercased())?.step else { return full }
        let known = [keyStep, quotaStep, slowStep, networkStep, "Re-enter the key", "Wait a minute",
                     "Try again in a minute", "Check your connection"]
        if known.contains(where: { full.contains($0) }) { return full }
        return full + (full.hasSuffix(".") ? " " : ". ") + step
    }

    // MARK: - The connection to the brain

    /// Lost the connection; Freefall is trying again by itself.
    public static func reconnecting(reason: String, attempt: Int, of total: Int) -> CompanionNotice {
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return CompanionNotice(
            short: ffText("Lost the brain. Reconnecting"),
            full: ffText("Freefall lost its connection to the brain") + (why.isEmpty ? "" : " (\(why))")
                + ffText(". It is reconnecting by itself (try {0} of {1}). Nothing runs until it is back.", attempt, total))
    }

    /// Back after a lost connection.
    public static let reconnected = CompanionNotice(
        short: ffText("Back online"),
        full: ffText("Freefall is connected to the brain again. A task that was running when the connection dropped was stopped; ask again to run it."))

    /// Every try failed: the user decides what next.
    public static func gaveUp(reason: String, tries: Int) -> CompanionNotice {
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return CompanionNotice(
            short: ffText("Can't reach the brain"),
            full: ffText("Freefall could not reach the brain after {0} tries", tries) + (why.isEmpty ? "" : " (\(why))")
                + ffText(". Check Settings > Brain, or ask again to try once more."))
    }

    // MARK: - Live

    /// Live was refused because the voice stays on this Mac. Names what keeps
    /// Live off: the speech `model` picked, the "Voice stays on this Mac"
    /// switch (`whisperServer`), or, with neither set in the app, the
    /// connected brain's own choice. Both settings are named when both are
    /// on: changing only one would leave Live refused. What to do comes
    /// first, because the bubble cuts long text. For a setting it never says
    /// the voice stays here: a brain someone else started can ignore it.
    public static func liveRefused(model: LocalSpeechModel?, whisperServer: Bool) -> CompanionNotice {
        let why = ffText(" Live streams your voice to its model.")
        if let model {
            return CompanionNotice(
                short: ffText("{0} is picked: Live is off", model.name),
                full: (whisperServer
                    ? ffText("To use Live, in Settings > Voice choose Cloud for Speech recognition and turn off Voice stays on this Mac.")
                    : ffText("To use Live, choose Cloud instead of {0} in Settings > Voice > Speech recognition.", model.name)) + why)
        }
        if whisperServer {
            return CompanionNotice(
                short: ffText("Voice stays on this Mac: Live is off"),
                full: ffText("To use Live, turn off Voice stays on this Mac in Settings > Voice.") + why)
        }
        return CompanionNotice(
            short: ffText("The brain keeps voice local: Live is off"),
            full: ffText("To use Live, start the brain with a cloud --stt, or set stt in ~/.config/freefall/config.toml. ")
                + ffText("If you just changed Settings > Voice, try again in a moment."))
    }
}

/// When to try the brain again after the connection drops: a few quick tries
/// that back off, then stop and say so. Pure, so the schedule is testable.
public struct ReconnectPolicy: Equatable, Sendable {
    public let delays: [Double]

    public init(delays: [Double] = [0.5, 1, 2, 4, 8]) { self.delays = delays }

    public var tries: Int { delays.count }

    /// Seconds before try `attempt` (1-based), or nil when every try is used.
    public func delay(before attempt: Int) -> Double? {
        attempt >= 1 && attempt <= delays.count ? delays[attempt - 1] : nil
    }
}

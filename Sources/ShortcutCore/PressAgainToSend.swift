import Foundation

/// A missing preference keeps the third-press send disabled.
enum PressAgainToSendPreference {
    static let storageKey = "press_again_to_send_enabled"
    static let defaultEnabled = false

    static func load(from defaults: UserDefaults) -> Bool {
        (defaults.object(forKey: storageKey) as? Bool) ?? defaultEnabled
    }
}

/// Lets the shortcut press that stopped a dictation press Return on its next press.
struct PressAgainToSend {
    enum Decision: Equatable {
        case notHandled
        case ignore
        case send
    }

    static let window: TimeInterval = 4
    /// How long a press waits for its transcript, in case the insertion never completes.
    static let insertionTimeout: TimeInterval = 1
    /// Keys of one chord arrive separately, so Fn can activate Hold to Talk just before or after Command-Fn.
    static let chordInterval: TimeInterval = 0.3

    private enum Phase {
        case idle
        case inserting(until: TimeInterval)
        case ready(until: TimeInterval)
        case sent(at: TimeInterval)
    }

    private var phase: Phase = .idle
    private var shortcut: ShortcutEvent?
    private var sendsOnceInserted = false

    /// Only a press that stops counts; releasing Hold to Talk leaves no button to press again.
    mutating func recordingStopped(by event: ShortcutEvent) {
        cancel()
        if event == .toggleActivated || event == .holdActivated { shortcut = event }
    }

    mutating func insertionStarted(now: TimeInterval) {
        guard shortcut != nil else { return }
        phase = .inserting(until: now + Self.insertionTimeout)
    }

    /// Returns `.send` when the press already happened, `.ignore` when the window opened.
    mutating func inserted(now: TimeInterval) -> Decision {
        guard case .inserting = phase else { return .notHandled }
        if sendsOnceInserted {
            markSent(now: now)
            return .send
        }
        phase = .ready(until: now + Self.window)
        return .ignore
    }

    mutating func handle(_ event: ShortcutEvent, now: TimeInterval) -> Decision {
        guard event == .toggleActivated || event == .holdActivated, let shortcut else { return .notHandled }
        switch phase {
        case .idle:
            return .notHandled
        case .inserting(let deadline):
            // Like transcription, insertion ignores new recordings; starting one would drop its target.
            guard now < deadline else { return .notHandled }
            if event == shortcut { sendsOnceInserted = true }
            return .ignore
        case .ready(let deadline):
            guard now < deadline else {
                cancel()
                return .notHandled
            }
            if event == shortcut {
                markSent(now: now)
                return .send
            }
            if event == .holdActivated {
                phase = .ready(until: min(deadline, now + Self.chordInterval))
            } else {
                cancel()
            }
            return .notHandled
        case .sent(let time):
            return now - time < Self.chordInterval ? .ignore : .notHandled
        }
    }

    mutating func cancel() {
        phase = .idle
        shortcut = nil
        sendsOnceInserted = false
    }

    private mutating func markSent(now: TimeInterval) {
        phase = .sent(at: now)
        sendsOnceInserted = false
    }
}

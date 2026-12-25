import Foundation

enum PressAgainToSendTests {
    static func run() {
        testPreferenceDefaultsToOff()
        testSameShortcutSendsOnceInsideWindow()
        testWindowExpires()
        testHoldReleaseDoesNotOfferSend()
        testLockedHoldShortcutSends()
        testPressBeforeInsertionIsHeld()
        testFailedInsertionReleasesShortcut()
        testCancelReturnsShortcutToRecording()
        testDefaultChordSendsInEitherKeyOrder()
        testHoldRecordingLaterLatchedDoesNotSend()
    }

    private static func ready(_ event: ShortcutEvent = .toggleActivated) -> PressAgainToSend {
        var send = PressAgainToSend()
        send.recordingStopped(by: event)
        send.insertionStarted(now: 10)
        TestSupport.expectEqual(send.inserted(now: 10.2), .ignore)
        return send
    }

    private static func testPreferenceDefaultsToOff() {
        let suite = "FreeFlowTests.PressAgainToSend.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        TestSupport.expect(!PressAgainToSendPreference.load(from: defaults), "Pressing again to send must default to off")
        defaults.set(true, forKey: PressAgainToSendPreference.storageKey)
        TestSupport.expect(PressAgainToSendPreference.load(from: defaults), "A saved choice must be kept")
    }

    private static func testSameShortcutSendsOnceInsideWindow() {
        var send = ready()
        TestSupport.expectEqual(send.handle(.toggleDeactivated, now: 11), .notHandled)
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 14.1), .send)
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 15), .notHandled)
    }

    private static func testWindowExpires() {
        var send = ready()
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 14.2), .notHandled)
    }

    private static func testHoldReleaseDoesNotOfferSend() {
        var send = PressAgainToSend()
        send.recordingStopped(by: .holdDeactivated)
        send.insertionStarted(now: 10)
        TestSupport.expectEqual(send.inserted(now: 10.2), .notHandled)
        TestSupport.expectEqual(send.handle(.holdActivated, now: 11), .notHandled)
    }

    private static func testLockedHoldShortcutSends() {
        var send = ready(.holdActivated)
        TestSupport.expectEqual(send.handle(.holdActivated, now: 11), .send)
        var other = ready(.holdActivated)
        TestSupport.expectEqual(other.handle(.toggleActivated, now: 11), .notHandled)
        TestSupport.expectEqual(other.handle(.holdActivated, now: 11.1), .notHandled)
    }

    private static func testPressBeforeInsertionIsHeld() {
        var send = PressAgainToSend()
        send.recordingStopped(by: .toggleActivated)
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 9), .notHandled)
        send.insertionStarted(now: 10)
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 10.1), .ignore)
        TestSupport.expectEqual(send.handle(.holdActivated, now: 10.1), .ignore)
        TestSupport.expectEqual(send.inserted(now: 10.2), .send)
        TestSupport.expectEqual(send.inserted(now: 10.3), .notHandled)
    }

    private static func testFailedInsertionReleasesShortcut() {
        var send = PressAgainToSend()
        send.recordingStopped(by: .toggleActivated)
        send.insertionStarted(now: 10)
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 11), .notHandled)
    }

    private static func testCancelReturnsShortcutToRecording() {
        var send = ready()
        send.cancel()
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 11), .notHandled)
    }

    /// Command-Fn contains Fn, so both shortcuts activate from one chord.
    private static func testDefaultChordSendsInEitherKeyOrder() {
        let configuration = ShortcutConfiguration(hold: .defaultHold, toggle: .defaultToggle)
        for keyCodes in [[55, 63], [63, 55]] as [[UInt16]] {
            var send = ready()
            var input = ShortcutInputState()
            var decisions: [PressAgainToSend.Decision] = []
            for (index, keyCode) in keyCodes.enumerated() {
                let result = ShortcutMatcher.reduce(
                    state: input, event: .modifierChanged(keyCode: keyCode, isDown: true), configuration: configuration
                )
                input = result.state
                decisions += result.emittedEvents.map { send.handle($0, now: 11 + Double(index) * 0.05) }
            }
            let expected: [PressAgainToSend.Decision] = keyCodes.first == 55 ? [.send, .ignore] : [.notHandled, .send]
            TestSupport.expectEqual(decisions, expected)
        }
    }

    private static func testHoldRecordingLaterLatchedDoesNotSend() {
        var send = ready()
        TestSupport.expectEqual(send.handle(.holdActivated, now: 11), .notHandled)
        TestSupport.expectEqual(send.handle(.toggleActivated, now: 12), .notHandled)
    }
}

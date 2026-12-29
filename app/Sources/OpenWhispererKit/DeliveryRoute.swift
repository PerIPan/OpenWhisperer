import Foundation

/// Where a finished dictation goes: to its target, or nowhere. Never to the app in front.
///
/// Hakan's rule of 8 Dec 2026. The app acts only on what is decided here, so a guard that is
/// taken out fails `DeliveryRouteChecks`; while the guards lived in `DictationManager`, all of
/// them could go with every test green.
public enum DeliveryRoute: Equatable {
    /// 0: nothing was captured, so there is no target to protect, and the keys go to the app in front.
    /// Never when that is Open Whisperer itself.
    case deliver(to: Int32)
    case refuse(DeliveryRefusal)

    /// - Parameters:
    ///   - focus: App Focus, which overrides the captured app when it is on.
    ///   - captured: the app the dictation started in; 0 when none was captured.
    ///   - front: the app in front now; nil when macOS names none.
    ///   - own: Open Whisperer, which is in front while one of its windows is. Through 2.2.1 a dictation
    ///     without a target went into that window, Return included.
    public static func decide(focus: AutoFocusResolution, captured: Int32, front: Int32?, own: Int32,
                              isAlive: (Int32) -> Bool, appName: (FocusTarget) -> String) -> DeliveryRoute {
        let target: Int32
        switch focus {
        case .off: target = captured
        case .running(let pid): target = pid
        case .notRunning(let app): return .refuse(.focusAppNotOpen(appName: appName(app)))
        }
        if target == 0 { return front == own ? .refuse(.noAppToTypeInto) : .deliver(to: 0) }
        return isAlive(target) ? .deliver(to: target) : .refuse(.targetQuit)
    }

    /// Whether a key event posted now reaches `target`: it goes to whatever app is in front, but into an
    /// open menu first.
    /// - Parameter inUse: Open Whisperer itself follows the pointer or a menu. Its menu in the menu bar has
    ///   the keys while the target still counts as the app in front: letters select an item and Return
    ///   picks it, Quit too.
    public static func keysReach(_ target: Int32, front: Int32?, inUse: Bool, isAlive: (Int32) -> Bool) -> Bool {
        !inUse && (target == 0 || (front == target && isAlive(target)))
    }

    /// What was about to be typed when the keys no longer reached the target.
    public enum Keys: Equatable, Sendable {
        case firstText
        case moreText
        /// `afterText` is false for a bare trigger word: nothing was typed before it.
        case enter(afterText: Bool)
    }

    /// What to tell the user about keys that were not typed. `inUse` as for `keysReach`.
    public static func refusal(of keys: Keys, appName: String, targetAlive: Bool, inUse: Bool) -> DeliveryRefusal {
        if inUse { return .openWhispererInUse(keys) }
        switch keys {
        case .firstText: return targetAlive ? .notInFront(appName: appName) : .targetQuit
        case .moreText: return .partlyTyped(appName: appName)
        case .enter(afterText: true): return .notSubmitted(appName: appName)
        case .enter(afterText: false): return .enterNotPressed(appName: appName)
        }
    }

    // MARK: - Typing with key events

    /// What became of one key event.
    public enum KeyPost: Equatable, Sendable {
        case posted
        /// The target was not in front, or Open Whisperer had the keys itself (`keysReach`).
        case notInFront
        /// Open Whisperer does not have the Accessibility permission.
        case notAllowed
        /// macOS made no key event.
        case failed
    }

    /// How the typing of a text ended. `after`: the pieces that were typed before it stopped.
    public enum Typing: Equatable, Sendable {
        /// Every piece was posted.
        case typed
        case notInFront(after: Int)
        case notAllowed(after: Int)
        case failed(after: Int)
    }

    /// Types `text`, one key event for each of its `TypedText.chunks`, and says once how that ended:
    /// `.typed` only after the last piece. The first piece that was not posted ends it, and nothing is
    /// typed after it.
    /// - Parameters:
    ///   - post: posts one piece.
    ///   - wait: calls back after a moment, in which the app takes the piece in.
    public static func type(_ text: String, post: @escaping ([UInt16]) -> KeyPost,
                            wait: @escaping (@escaping () -> Void) -> Void,
                            completion: @escaping (Typing) -> Void) {
        let pieces = TypedText.chunks(text)
        func typePiece(_ index: Int) {
            guard index < pieces.count else { return completion(.typed) }
            switch post(pieces[index]) {
            case .posted: wait { typePiece(index + 1) }
            case .notInFront: completion(.notInFront(after: index))
            case .notAllowed: completion(.notAllowed(after: index))
            case .failed: completion(.failed(after: index))
            }
        }
        typePiece(0)
    }

    /// Why the text is not in the app, or not all of it; nil when the whole text was typed.
    public static func refusal(after typing: Typing, appName: String, targetAlive: Bool, inUse: Bool) -> DeliveryRefusal? {
        switch typing {
        case .typed: return nil
        case .notInFront(let typed):
            return refusal(of: typed == 0 ? .firstText : .moreText, appName: appName, targetAlive: targetAlive, inUse: inUse)
        case .notAllowed(let typed): return .typingNotAllowed(inPart: typed > 0)
        case .failed(let typed): return .typingFailed(inPart: typed > 0)
        }
    }
}

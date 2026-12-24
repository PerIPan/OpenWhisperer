import Foundation

/// Where a finished dictation goes: to its target, or nowhere. Never to the app in front.
///
/// Hakan's rule of 8 Dec 2026. The app acts only on what is decided here, so a guard that is
/// taken out fails `DeliveryRouteChecks`; while the guards lived in `DictationManager`, all of
/// them could go with every test green.
public enum DeliveryRoute: Equatable {
    /// 0: nothing was captured, so there is no target to protect.
    case deliver(to: Int32)
    case refuse(DeliveryRefusal)

    /// - Parameters:
    ///   - focus: App Focus, which overrides the captured app when it is on.
    ///   - captured: the app the dictation started in; 0 when none was captured.
    public static func decide(focus: AutoFocusResolution, captured: Int32,
                              isAlive: (Int32) -> Bool, appName: (FocusTarget) -> String) -> DeliveryRoute {
        let target: Int32
        switch focus {
        case .off: target = captured
        case .running(let pid): target = pid
        case .notRunning(let app): return .refuse(.focusAppNotOpen(appName: appName(app)))
        }
        return target == 0 || isAlive(target) ? .deliver(to: target) : .refuse(.targetQuit)
    }

    /// Whether a key event posted now reaches `target`: it goes to whatever app is in front.
    public static func keysReach(_ target: Int32, front: Int32?, isAlive: (Int32) -> Bool) -> Bool {
        target == 0 || (front == target && isAlive(target))
    }

    /// What was about to be typed when the keys no longer reached the target.
    public enum Keys: Equatable, Sendable {
        case firstText
        case moreText
        /// `afterText` is false for a bare trigger word: nothing was typed before it.
        case enter(afterText: Bool)
    }

    /// What to tell the user about keys that were not typed.
    public static func refusal(of keys: Keys, appName: String, targetAlive: Bool) -> DeliveryRefusal {
        switch keys {
        case .firstText: return targetAlive ? .notInFront(appName: appName) : .targetQuit
        case .moreText: return .partlyTyped(appName: appName)
        case .enter(afterText: true): return .notSubmitted(appName: appName)
        case .enter(afterText: false): return .enterNotPressed(appName: appName)
        }
    }
}

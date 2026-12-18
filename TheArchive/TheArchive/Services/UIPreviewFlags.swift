#if DEBUG && targetEnvironment(simulator)
import Foundation

/// Launch flags used only for simulator screenshot and layout passes.
///
/// `-uiPreviewTab <n>` opens the app on a specific tab. The `-uiPreview` flag
/// that once skipped the Sign in with Apple gate went with the gate.
enum UIPreviewFlags {
    static let tabArg = "-uiPreviewTab"

    private static var arguments: [String] { ProcessInfo.processInfo.arguments }

    /// The tab index requested via `-uiPreviewTab <n>`, if any.
    static var requestedTab: Int? {
        guard let i = arguments.firstIndex(of: tabArg), i + 1 < arguments.count else { return nil }
        return Int(arguments[i + 1])
    }
}
#endif

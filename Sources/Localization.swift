import Foundation

/// SwiftUI and the AppKit menu share the same localized strings. The spoken
/// language can change separately from the macOS interface language.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let value = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? value : String(format: value, locale: Locale.current, arguments: arguments)
}

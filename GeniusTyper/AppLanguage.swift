import AppKit
import SwiftUI

/// Genius Typer's own language (as MeetRec's `AppLanguage`): as the system's, or fixed. macOS keeps
/// it as the app's `AppleLanguages` (the same setting as System Settings → General → Language &
/// Region → Applications) and applies it only at launch, so a change offers a restart. Russian is
/// the source; English is in `Localizable.xcstrings` (`scripts/l10n.py`). On a system in neither
/// language the app is in English.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ru, en
    var id: String { rawValue }

    /// Each language in its own words.
    var title: String {
        switch self {
        case .system: return String(localized: "Как в системе")
        case .ru: return "Русский"
        case .en: return "English"
        }
    }

    /// The app's own choice (its defaults domain, not the global list of languages).
    static var chosen: AppLanguage {
        let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        guard let first = (domain?["AppleLanguages"] as? [String])?.first else { return .system }
        return first.hasPrefix("en") ? .en : first.hasPrefix("ru") ? .ru : .system
    }

    static func choose(_ language: AppLanguage) {
        if language == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
        }
        Log.info("Language: \(language.rawValue) (after a restart: \(nextLocalization), now: \(currentLocalization))", "app")
    }

    /// The localization the running app uses.
    static var currentLocalization: String { Bundle.main.preferredLocalizations.first ?? "ru" }

    /// The localization the next launch will use.
    static var nextLocalization: String {
        let preferences = UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? Locale.preferredLanguages
        return Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: preferences).first ?? "ru"
    }

    /// Quits (Caps Lock given back as on any quit) and opens Genius Typer again once this process is gone.
    static func relaunch() {
        let script = "while /bin/kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$0\""
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, Bundle.main.bundlePath]
        do {
            try process.run()
            Log.info("Restarting for the language", "app")
            NSApp.terminate(nil)
        } catch {
            Log.error("Could not restart: \(Log.describe(error))")
        }
    }
}

/// Основное → "Язык": a menu and, when the choice differs from what is shown, a restart.
struct LanguageRow: View {
    @State private var chosen = AppLanguage.chosen
    @State private var next = AppLanguage.nextLocalization

    var body: some View {
        LabeledContent {
            Menu {
                ForEach(AppLanguage.allCases) { language in
                    Button(language.title) {
                        chosen = language
                        AppLanguage.choose(language)
                        next = AppLanguage.nextLocalization
                    }
                }
            } label: {
                Text(chosen.title)
            }
            .fixedSize()
        } label: {
            Text("Язык")
            if next != AppLanguage.currentLocalization {
                HStack(spacing: 8) {
                    Text("Язык сменится после перезапуска").font(.caption).foregroundStyle(.secondary)
                    Button("Перезапустить") { AppLanguage.relaunch() }
                        .controlSize(.small)
                }
            }
        }
    }
}

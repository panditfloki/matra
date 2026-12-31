import Foundation

struct ReleaseNote: Equatable {
    let version: String
    let headline: String
    let changes: [Change]

    struct Change: Equatable {
        let title: String
        let detail: String
        init(title: String, detail: String = "") {
            self.title = title
            self.detail = detail
        }
    }
}

/// Product release notes are bundled so they remain readable offline.
enum ReleaseNotes {
    static var all: [ReleaseNote] {
        [ReleaseNote(
            version: "1.9.1",
            headline: "Live usage for Grok Build and Antigravity",
            changes: [
                .init(title: "Grok Build", detail: "Turn on Grok Build in AI Sources to read the weekly limit from your signed-in CLI. If Grok Bot shares your plan, you only need Grok Build."),
                .init(title: "Antigravity", detail: "The default profile now reads five-hour and weekly limits from the Antigravity CLI."),
                .init(title: "Show what’s left", detail: "In Display, turn on Show remaining instead of used to see the allowance you have left."),
                .init(title: "Preferences and updates", detail: "Normal launch reads your enabled providers. You choose when to update. By default, automatic installation is off.")
            ]), ReleaseNote(
            version: "0.2.0",
            headline: "The native Mac app, with a shared cross-platform foundation.",
            changes: [
                .init(title: "Native Mac interface", detail: "Your existing notch, dashboard and settings retain their native Mac design. Normal launch reads your enabled providers. Sample data is an explicit preview mode."),
                .init(title: "Separate development app", detail: "Development settings, app storage and integration names are separate from the installed app. Production updates and automatic installation are disabled in this channel."),
                .init(title: "Shared calculations", detail: "Usage selection and cost calculations share the same tested core with Windows and Linux. Missing prices and readings remain unavailable.")
            ]), ReleaseNote(
            version: "1.8.5",
            headline: "The menu bar, with the detail beside it.",
            changes: [
                .init(title: "Menu bar tabs", detail: "Overview plus a tab for each enabled provider, switched from the reading already on screen."),
                .init(title: "Detail beside the popover", detail: "Hover or pin a provider to open its detail in a panel next to the popover. The popover keeps its width."),
                .init(title: "Brand colours", detail: "Off by default; colours provider marks in the menu bar, notch and app; quota colours keep their meaning. Quota colour turns red at 90% used."),
                .init(title: "Local usage and spend", detail: "Claude and Codex: local token counts and USD API-price estimates, read from an installed ccusage. Not your subscription bill. Normal launch reads your enabled providers. Unknown readings stay neutral."),
                .init(title: "Updates during the beta", detail: "Updates are installed manually from GitHub during the beta. A signed feed for automatic installation is not published. Your preferences stay in place.")
            ])]
    }

    static func note(for version: String) -> ReleaseNote? {
        all.first { $0.version == version }
    }

    static func unseen(in version: String, lastSeen: String?,
                       notes: [ReleaseNote] = ReleaseNotes.all) -> ReleaseNote? {
        guard lastSeen != version else { return nil }
        return notes.first { $0.version == version }
    }
}

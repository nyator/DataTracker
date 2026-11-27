import AppIntents
import WidgetKit

// Actions for Siri and the Shortcuts app. They run without opening the app,
// so a correction can be spoken ("Update DataTracker data left") or chained
// into a Shortcuts automation.

/// Data left, as MTN reports it (*124#): main bundle and midnight bundle together.
struct SetDataLeftIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Data Left"
    static var description = IntentDescription("Updates the bundle with the data left that MTN reports (*124#). Any midnight bundle left is taken off, since MTN counts both together.")

    @Parameter(title: "Data left (GB)", requestValueDialog: "How many gigabytes are left?")
    var gigabytes: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let tracker = UsageTracker.shared
        guard tracker.settings.bundleSizeGB > 0 else {
            return .result(dialog: "Enter your bundle size in DataTracker first.")
        }
        tracker.setBundleLeft(bytes: Budget.bytes(fromGB: gigabytes))
        WidgetCenter.shared.reloadAllTimelines()
        let s = tracker.snapshot()
        return .result(dialog: "Updated. \(DataFormat.string(s.bundleRemainingBytes)) left, and \(DataFormat.string(s.dailyBudgetBytes)) for today.")
    }
}

/// Data used so far in the bundle.
struct SetDataUsedIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Data Used"
    static var description = IntentDescription("Updates the bundle with how much data has been used so far.")

    @Parameter(title: "Data used (GB)", requestValueDialog: "How many gigabytes have you used?")
    var gigabytes: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let tracker = UsageTracker.shared
        tracker.setBundleUsed(bytes: Budget.bytes(fromGB: gigabytes))
        WidgetCenter.shared.reloadAllTimelines()
        let s = tracker.snapshot()
        return .result(dialog: "Updated. \(DataFormat.string(s.bundleRemainingBytes)) left.")
    }
}

/// A midnight bundle for tonight's window.
struct AddMidnightBundleIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Midnight Bundle"
    static var description = IntentDescription("Adds a midnight bundle for tonight. Mobile data used in the midnight window goes to it, not your main bundle.")

    @Parameter(title: "Size (GB)", requestValueDialog: "How many gigabytes is the midnight bundle?")
    var gigabytes: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let tracker = UsageTracker.shared
        tracker.setMidnightBundle(gb: gigabytes)
        WidgetCenter.shared.reloadAllTimelines()
        let s = tracker.settings
        return .result(dialog: "Added a \(DataFormat.string(Budget.bytes(fromGB: gigabytes))) midnight bundle for \(SettingsView.hourLabel(s.midnightStartHour))–\(SettingsView.hourLabel(s.midnightEndHour)).")
    }
}

/// Data left and today's budget. Returns GB left, for use in other shortcuts.
struct GetDataLeftIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Data Left"
    static var description = IntentDescription("Tells you how much data is left today and in your bundle.")

    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let s = UsageTracker.shared.refresh(evaluateAlerts: false).snapshot
        WidgetCenter.shared.reloadAllTimelines()
        let today = s.hasBudget
            ? "\(DataFormat.string(s.ringFigureBytes)) \(s.isOverToday ? "over" : "left") today"
            : "\(DataFormat.string(s.todayBytes)) used today"
        return .result(value: Budget.gb(fromBytes: s.bundleRemainingBytes),
                       dialog: "\(today), and \(DataFormat.string(s.bundleRemainingBytes)) left in your bundle.")
    }
}

/// Siri phrases. These appear in the Shortcuts app with no setup.
struct DataTrackerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: GetDataLeftIntent(),
                    phrases: ["How much data is left in \(.applicationName)",
                              "Check \(.applicationName)"],
                    shortTitle: "Data Left", systemImageName: "simcard")
        AppShortcut(intent: SetDataLeftIntent(),
                    phrases: ["Update \(.applicationName) data left",
                              "Set data left in \(.applicationName)"],
                    shortTitle: "Set Data Left", systemImageName: "arrow.triangle.2.circlepath")
        AppShortcut(intent: AddMidnightBundleIntent(),
                    phrases: ["Add a midnight bundle in \(.applicationName)",
                              "Add \(.applicationName) midnight bundle"],
                    shortTitle: "Add Midnight Bundle", systemImageName: "moon.stars")
    }
}

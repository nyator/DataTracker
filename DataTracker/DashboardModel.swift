import SwiftUI
import WidgetKit

@MainActor
final class DashboardModel: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot
    @Published private(set) var settings: BudgetSettings

    private let tracker: UsageTracker

    init(tracker: UsageTracker = .shared) {
        self.tracker = tracker
        self.snapshot = tracker.snapshot()
        self.settings = tracker.settings
    }

    /// Takes a reading, posts any due alerts, and refreshes the widget.
    /// Called on launch, on every return to the foreground, and every minute while open.
    func refresh() {
        Task {
            let result = tracker.refresh(evaluateAlerts: await Notifier.canPost())
            snapshot = result.snapshot
            // Siri or a Shortcut may have changed settings while the app was away.
            if tracker.settings != settings { settings = tracker.settings }
            await Notifier.post(thresholds: result.newAlerts, snapshot: result.snapshot)
            WidgetCenter.shared.reloadTimelines(ofKind: AppGroup.widgetKind)
        }
    }

    func update(_ newSettings: BudgetSettings) {
        var newSettings = newSettings
        // Once set up, stays set up, even if a Settings screen holds an older copy.
        newSettings.isSetUp = newSettings.isSetUp || settings.isSetUp
        guard newSettings != settings else { return }
        settings = newSettings
        tracker.updateSettings(newSettings)
        reloadSnapshot()
    }

    func setBundleUsed(gb: Double) {
        tracker.setBundleUsed(bytes: Budget.bytes(fromGB: gb))
        settings = tracker.settings
        reloadSnapshot()
    }

    /// The adaptive budget for today under `s`, whether or not `s` uses a fixed limit.
    func autoBudget(for s: BudgetSettings) -> Int64 {
        var auto = s
        auto.useFixedBudget = false
        return Budget.dailyBudget(auto, bundleUsed: snapshot.bundleUsedBytes,
                                  todayUsed: snapshot.todayBytes, now: Date())
    }

    /// Today's budget under `s`: the user's own limit, or the adaptive one.
    func effectiveBudget(for s: BudgetSettings) -> Int64 {
        s.useFixedBudget ? Budget.bytes(fromGB: s.fixedDailyBudgetGB) : autoBudget(for: s)
    }

    /// Hides the first-run card without entering anything.
    func skipSetup() {
        var s = settings
        s.isSetUp = true
        update(s)
    }

    /// Records a midnight bundle of `gb` for the current or next midnight window,
    /// or removes it when `gb` is nil or 0.
    func setMidnightBundle(gb: Double?) {
        tracker.setMidnightBundle(gb: gb)
        settings = tracker.settings
        reloadSnapshot()
    }

    /// What's left of tonight's midnight bundle (MTN's balance includes it).
    var midnightBundleLeft: Int64 { tracker.midnightBundleLeft() }

    /// Correction from the balance MTN reports: data left in the bundle.
    func setBundleLeft(gb: Double) {
        tracker.setBundleLeft(bytes: Budget.bytes(fromGB: gb))
        settings = tracker.settings
        reloadSnapshot()
    }

    /// Clears everything and starts again from zero (Settings → Reset everything).
    func resetEverything() {
        tracker.resetEverything()
        settings = tracker.settings
        reloadSnapshot()
    }

    func startNewBundleToday() {
        tracker.startNewBundleToday()
        settings = tracker.settings
        reloadSnapshot()
    }

    private func reloadSnapshot() {
        snapshot = tracker.snapshot()
        WidgetCenter.shared.reloadTimelines(ofKind: AppGroup.widgetKind)
    }
}

import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var model: DashboardModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    @State private var draft = BudgetSettings()
    @State private var usedSoFarGB: Double?
    @State private var confirmNewBundle = false
    @State private var correctionApplied = false
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var refreshStatus: UIBackgroundRefreshStatus = .available

    var body: some View {
        Form {
            Section {
                GBField("Size", value: $draft.bundleSizeGB)
                DatePicker("Start date", selection: $draft.startDate, displayedComponents: .date)
                Stepper(value: $draft.durationDays, in: 1...365) {
                    LabeledContent("Duration", value: "\(draft.durationDays) days")
                }
                LabeledContent("Ends", value: lastDay.formatted(date: .abbreviated, time: .omitted))
            } header: {
                Text("Bundle")
            }

            Section {
                Toggle("Use my own daily limit", isOn: $draft.useFixedBudget)
                if draft.useFixedBudget {
                    GBField("Daily limit", value: $draft.fixedDailyBudgetGB)
                } else {
                    LabeledContent("Today's budget", value: DataFormat.string(model.snapshot.dailyBudgetBytes))
                }
            } header: {
                Text("Daily budget")
            } footer: {
                Text(draft.useFixedBudget
                     ? "The same limit every day."
                     : "Data left at the start of the day ÷ days left, so the budget rises if you under-use and falls if you over-use.")
            }

            Section {
                AlertThresholdRows(settings: $draft, budgetBytes: model.effectiveBudget(for: draft))
            } header: {
                Text("Alerts")
            } footer: {
                Text("Each warning comes at most once per day, as a percentage of that day's budget.")
            }

            Section {
                GBField("Used so far", value: $usedSoFarGB,
                        placeholder: String(format: "%.2f", Budget.gb(fromBytes: model.snapshot.bundleUsedBytes)))
                // The button appears once there's a value to apply. A disabled
                // grey button here read like placeholder text.
                if let gb = usedSoFarGB {
                    Button {
                        model.setBundleUsed(gb: gb)
                        usedSoFarGB = nil
                        correctionApplied = true
                        hideKeyboard()
                    } label: {
                        Label("Apply: set used to \(gb.formatted(.number.precision(.fractionLength(0...2)))) GB",
                              systemImage: "checkmark.circle")
                    }
                } else if correctionApplied {
                    Label("Bundle usage updated", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }

                Button("Start new bundle today", role: .destructive) { confirmNewBundle = true }
            } header: {
                Text("Correction")
            } footer: {
                Text("Check your balance with MTN (e.g. *138#) and enter the bundle total used so far. Tracking continues from that figure.")
            }

            Section {
                Toggle("I use midnight bundles", isOn: $draft.midnightEnabled)
                if draft.midnightEnabled {
                    Picker("Starts", selection: $draft.midnightStartHour) {
                        ForEach(0..<24, id: \.self) { Text(Self.hourLabel($0)).tag($0) }
                    }
                    Picker("Ends", selection: $draft.midnightEndHour) {
                        ForEach(1...24, id: \.self) { Text(Self.hourLabel($0)).tag($0) }
                    }
                }
            } header: {
                Text("Midnight bundle")
            } footer: {
                Text(draft.midnightEnabled
                     ? "Mobile data used from \(Self.hourLabel(draft.midnightStartHour)) to \(Self.hourLabel(draft.midnightEndHour)) is counted as midnight data, not against your bundle or daily budget. Turn this off on nights you don't buy one."
                     : "Bought data that only works at night, like MTN's 00:00–05:00 bundles? Turn this on so night-time use isn't taken from your main bundle.")
            }

            Section {
                StatusRow(title: "Notifications", ok: notificationStatus == .authorized || notificationStatus == .provisional,
                          detail: notificationText)
                StatusRow(title: "Background App Refresh", ok: refreshStatus == .available,
                          detail: refreshStatus == .available ? "On" : "Off: alerts only update when you open the app")
                LabeledContent("Last background run") {
                    if let last = BackgroundRefresh.lastRunDate {
                        Text("\(last.formatted(.relative(presentation: .named))) · \(BackgroundRefresh.runCount) total")
                    } else {
                        Text("Not yet")
                    }
                }
                if notificationStatus == .denied || refreshStatus != .available {
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } header: {
                Text("Permissions")
            }

            Section {
                NavigationLink {
                    HelpView()
                } label: {
                    Label("How to use DataTracker", systemImage: "questionmark.circle")
                }
            }

            Section {
                Button("Reset everything", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Clears your bundle, settings and usage history, and starts again from zero.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.page)
        .navigationTitle("Settings")
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }
            }
        }
        .onAppear { draft = model.settings }
        .onChange(of: draft) { _, newValue in model.update(sanitized(newValue)) }
        .onChange(of: usedSoFarGB) { _, newValue in
            if newValue != nil { correctionApplied = false }
        }
        .confirmationDialog("Start a new bundle today?", isPresented: $confirmNewBundle, titleVisibility: .visible) {
            Button("Start new bundle", role: .destructive) {
                model.startNewBundleToday()
                draft = model.settings
            }
        } message: {
            Text("Sets the start date to today and bundle usage to 0. Daily history is kept.")
        }
        .confirmationDialog("Reset everything?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset everything", role: .destructive) {
                model.resetEverything()
                usedSoFarGB = nil
                correctionApplied = false
                dismiss()
            }
        } message: {
            Text("Your bundle details, settings and daily history are deleted, and counting starts from zero. This can't be undone.")
        }
        .task { await refreshPermissionStatus() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task { await refreshPermissionStatus() }
        }
    }

    private var lastDay: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: Budget.endDate(draft)) ?? draft.startDate
    }

    private var notificationText: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: return "On"
        case .denied: return "Off: you won't get budget alerts"
        default: return "Not requested yet"
        }
    }

    private func sanitized(_ s: BudgetSettings) -> BudgetSettings {
        var s = s
        s.bundleSizeGB = max(s.bundleSizeGB, 0)
        s.fixedDailyBudgetGB = max(s.fixedDailyBudgetGB, 0)
        s.durationDays = max(s.durationDays, 1)
        s.midnightStartHour = min(max(s.midnightStartHour, 0), 23)
        s.midnightEndHour = min(max(s.midnightEndHour, s.midnightStartHour + 1), 24)
        return s
    }

    /// "00:00", "05:00", … "24:00".
    static func hourLabel(_ hour: Int) -> String { String(format: "%02d:00", hour) }

    private func refreshPermissionStatus() async {
        notificationStatus = await Notifier.authorizationStatus()
        refreshStatus = UIApplication.shared.backgroundRefreshStatus
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

private struct StatusRow: View {
    let title: String
    let ok: Bool
    let detail: String

    var body: some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

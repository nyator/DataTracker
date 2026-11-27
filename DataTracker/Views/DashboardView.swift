import Charts
import SwiftUI

/// The one screen: today's ring, three figures, and three small cards.
struct DashboardView: View {
    @EnvironmentObject private var model: DashboardModel
    @State private var showLimit = false
    @State private var showMidnight = false
    @State private var showBalance = false

    var body: some View {
        let s = model.snapshot
        ScrollView {
            VStack(spacing: 16) {
                Header(snapshot: s, fixedBudget: model.settings.useFixedBudget)

                if !s.hasCellularInterface {
                    NoticeCard(systemImage: "antenna.radiowaves.left.and.right.slash",
                               text: "No mobile data connection found. Mobile data is only measured on an iPhone with a SIM.")
                }
                if s.daysLeft == 0 && !model.settings.useFixedBudget {
                    NoticeCard(systemImage: "calendar.badge.exclamationmark",
                               text: "This bundle's period has ended. Start a new bundle in Settings.")
                }
                if !model.settings.isSetUp {
                    SetupCard(skip: model.skipSetup)
                }

                TodayHero(snapshot: s)

                StatRow(snapshot: s, isOwnLimit: model.settings.useFixedBudget) { showLimit = true }
                    .padding(.bottom, 8)

                TodayCard(snapshot: s) { showMidnight = true }
                BundleCard(snapshot: s) { showBalance = true }
                WeekCard(snapshot: s)

                Footer(lastSample: s.lastSampleDate)
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
        .background(WashBackground(color: s.level.wash).ignoresSafeArea())
        .animation(.easeInOut(duration: 0.4), value: s.level)
        .refreshable { model.refresh() }
        .sheet(isPresented: $showLimit) { LimitSheet() }
        .sheet(isPresented: $showMidnight) { MidnightSheet() }
        .sheet(isPresented: $showBalance) { BalanceSheet() }
    }
}

/// "Monday 9 Nov" in a glass pill, days left under it, and the Settings button.
private struct Header: View {
    let snapshot: UsageSnapshot
    let fixedBudget: Bool

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                (Text(snapshot.date.formatted(.dateTime.weekday(.wide))).fontWeight(.bold)
                 + Text(" " + snapshot.date.formatted(.dateTime.day().month(.abbreviated))))
                    .font(.title3)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.leading, 10)
            }
            Spacer(minLength: 12)
            NavigationLink {
                SettingsView()
            } label: {
                GlassCircle(systemImage: "gearshape")
            }
            .accessibilityLabel("Settings")
        }
        .padding(.top, 8)
    }

    private var subtitle: String {
        if fixedBudget && snapshot.daysLeft == 0 { return "Your own daily limit" }
        return "\(snapshot.daysLeft) \(snapshot.daysLeft == 1 ? "day" : "days") left in your bundle"
    }
}

/// The ring drains as today's budget is used. Past the budget it refills in
/// pink to show how far over (a quarter ring = 25% over).
private struct TodayHero: View {
    let snapshot: UsageSnapshot

    @ScaledMetric(relativeTo: .largeTitle) private var ringSize: CGFloat = 270

    var body: some View {
        let size = min(ringSize, 320)
        let over = snapshot.isOverToday
        HeroRing(fraction: snapshot.ringFraction, colors: snapshot.level.ringColors) {
            VStack(spacing: 6) {
                figureText(snapshot.ringFigureBytes, font: FigureFont.hero, unitFont: .title3.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(snapshot.hasBudget ? (over ? "over today's budget" : "left today") : "used today")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                status
                    .font(Theme.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .padding(.top, 4)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: size * 0.56)
        }
        .frame(width: size, height: size)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// During the midnight window, data goes to the midnight bundle, so say so.
    @ViewBuilder private var status: some View {
        if snapshot.isMidnightNow {
            Label("Midnight bundle", systemImage: "moon.stars.fill")
        } else if !snapshot.hasBudget {
            Text("No bundle set")
        } else {
            HStack(spacing: 6) {
                Circle().fill(snapshot.level.ringColors.last ?? .white).frame(width: 7, height: 7)
                Text(snapshot.level.label)
            }
        }
    }
}

/// Daily limit (opens the sheet), used today, and the amount from tomorrow.
private struct StatRow: View {
    let snapshot: UsageSnapshot
    let isOwnLimit: Bool
    let editLimit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: editLimit) {
                stat(isOwnLimit ? "My limit" : "Daily limit", snapshot.dailyBudgetBytes, chevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Set your own daily limit and when you're warned")
            stat("Used today", snapshot.todayBytes)
            stat("From tomorrow", snapshot.recommendedFromTomorrowBytes)
        }
    }

    private func stat(_ label: String, _ bytes: Int64, chevron: Bool = false) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 3) {
                Text(label)
                if chevron { Image(systemName: "chevron.right").imageScale(.small) }
            }
            .font(Theme.caption)
            .foregroundStyle(Theme.secondaryText)
            figureText(bytes, font: FigureFont.stat, unitFont: .footnote)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Today's data by kind. Only mobile data counts against the budget.
private struct TodayCard: View {
    let snapshot: UsageSnapshot
    let editMidnight: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            row("Mobile data", "antenna.radiowaves.left.and.right", snapshot.todayBytes,
                note: nil, color: snapshot.level.ringColors.last ?? .white)
            Divider().overlay(Theme.hairline)
            row("Wi-Fi", "wifi", snapshot.todayWifiBytes, note: "Not counted", color: Palette.teal)
            Divider().overlay(Theme.hairline)
            Button(action: editMidnight) { midnightRow }
                .buttonStyle(.plain)
                .accessibilityHint(snapshot.hasMidnightBundle ? "Change or remove tonight's midnight bundle"
                                                              : "Add a midnight bundle for tonight")
        }
        .plainCard()
    }

    /// The midnight bundle: what's used of it, when it starts, or a prompt to add one.
    @ViewBuilder private var midnightRow: some View {
        let s = snapshot
        let window = "\(SettingsView.hourLabel(s.midnightStartHour))–\(SettingsView.hourLabel(s.midnightEndHour))"
        if s.isMidnightNow {
            let usedUp = s.todayMidnightBytes >= s.midnightBundleBytes
            row("Midnight", "moon.stars.fill", s.todayMidnightBytes,
                note: usedUp ? "Used up · now counted on your bundle"
                             : "of \(DataFormat.string(s.midnightBundleBytes)) · until \(SettingsView.hourLabel(s.midnightEndHour))",
                color: Palette.magenta, chevron: true)
        } else if s.hasMidnightBundle {
            row("Midnight", "moon.stars.fill", s.midnightBundleBytes,
                note: "Tonight \(window)", color: Palette.magenta, chevron: true)
        } else if s.todayMidnightBytes > 0 {
            row("Midnight", "moon.stars.fill", s.todayMidnightBytes,
                note: "Last night · tap to add tonight's", color: Palette.magenta, chevron: true)
        } else {
            HStack(spacing: 12) {
                Image(systemName: "moon.stars")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.magenta)
                    .frame(width: 24)
                Text("Add midnight bundle").foregroundStyle(.white)
                Spacer()
                Image(systemName: "plus.circle.fill").foregroundStyle(Theme.secondaryText)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
    }

    private func row(_ title: String, _ icon: String, _ bytes: Int64, note: String?, color: Color,
                     chevron: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(.white)
                if let note {
                    Text(note).font(.caption).foregroundStyle(Theme.tertiaryText)
                }
            }
            Spacer(minLength: 8)
            figureText(bytes, font: .body.weight(.semibold), unitFont: .caption)
                .monospacedDigit()
            if chevron {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.tertiaryText)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// What's left of the bundle, with a bar, and a button to correct it from MTN.
private struct BundleCard: View {
    let snapshot: UsageSnapshot
    let update: () -> Void

    var body: some View {
        let s = snapshot
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Bundle").font(Theme.cardTitle).foregroundStyle(.white)
                Spacer()
                Text("\(s.daysLeft) \(s.daysLeft == 1 ? "day" : "days") left")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }
            (figureText(s.bundleRemainingBytes, font: .title2.weight(.bold), unitFont: .subheadline)
             + Text(" left of \(DataFormat.string(s.bundleBytes))").font(.subheadline).foregroundColor(Theme.secondaryText))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(Palette.teal)
                        .frame(width: max(g.size.width * (1 - min(s.bundleFraction, 1)), 8))
                }
            }
            .frame(height: 8)
            Button(action: update) {
                Label("Update from MTN", systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
            }
            .padding(.top, 4)
        }
        .plainCard()
    }
}

/// Mobile data for the last 7 days. Days over budget are pink.
private struct WeekCard: View {
    let snapshot: UsageSnapshot

    var body: some View {
        let days = Array(snapshot.history.suffix(7))
        VStack(alignment: .leading, spacing: 12) {
            Text("Last 7 days").font(Theme.cardTitle).foregroundStyle(.white)
            Chart(days) { day in
                BarMark(x: .value("Day", day.date, unit: .day),
                        y: .value("GB", Budget.gb(fromBytes: day.bytes)), width: .ratio(0.55))
                    .foregroundStyle(color(day, isToday: day.id == days.last?.id))
                    .cornerRadius(4)
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .frame(height: 110)
        }
        .plainCard()
    }

    private func color(_ day: UsageSnapshot.Day, isToday: Bool) -> Color {
        if day.budgetBytes > 0 && day.bytes > day.budgetBytes { return Color(hex: 0xF472B6) }
        return isToday ? Palette.skyBlue : Palette.skyBlue.opacity(0.4)
    }
}

/// First-run prompt: the counters can't see usage from before the app was
/// installed, so ask for the bundle's start date and usage so far.
private struct SetupCard: View {
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Set up your bundle")
                .font(Theme.cardTitle)
                .foregroundStyle(.white)
            Text("Enter your bundle's size, when it started, and how much you've used so far (check with MTN, e.g. *124#).")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            HStack(spacing: 8) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Text("Set up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(.white))
                }
                Button(action: skip) {
                    Text("Skip")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
            }
        }
        .plainCard()
    }
}

private struct NoticeCard: View {
    let systemImage: String
    let text: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.subheadline)
            .foregroundStyle(.white)
            .plainCard()
    }
}

private struct Footer: View {
    let lastSample: Date?

    var body: some View {
        if let lastSample {
            Text("Updated \(lastSample.formatted(.relative(presentation: .named)))")
                .font(.caption2)
                .foregroundStyle(Theme.tertiaryText)
                .padding(.top, 4)
        }
    }
}

#Preview {
    NavigationStack { DashboardView() }
        .environmentObject(DashboardModel())
        .preferredColorScheme(.dark)
}

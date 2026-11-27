import SwiftUI

/// "Midnight bundle" sheet, opened from the dashboard's Today card: enter the
/// size of a midnight bundle bought for tonight, or remove it.
struct MidnightSheet: View {
    @EnvironmentObject private var model: DashboardModel
    @Environment(\.dismiss) private var dismiss
    @State private var sizeGB: Double?

    private static let presets: [Double] = [5, 10, 25, 50]

    var body: some View {
        let s = model.settings
        let existing = s.activeMidnightBundle(now: Date())
        NavigationStack {
            Form {
                Section {
                    GBField("Size", value: $sizeGB, placeholder: "50")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Self.presets, id: \.self) { gb in
                                let selected = sizeGB == gb
                                Button {
                                    sizeGB = gb
                                } label: {
                                    Text("\(gb.formatted()) GB")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(selected ? .black : .white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(Capsule().fill(selected ? Color.white : Theme.overlay))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } header: {
                    Text(nightTitle(s))
                } footer: {
                    Text("Mobile data used in that window goes to this bundle instead of your main bundle. Once it's used up, the rest counts on your main bundle, as your network does.")
                }

                if existing != nil {
                    Section {
                        Button("Remove midnight bundle", role: .destructive) {
                            model.setMidnightBundle(gb: nil)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.page)
            .navigationTitle("Midnight bundle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.setMidnightBundle(gb: sizeGB)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled((sizeGB ?? 0) <= 0)
                }
            }
            .onAppear { sizeGB = existing?.sizeGB }
        }
        .preferredColorScheme(.dark)
        .tint(.white)
    }

    /// "Tonight, Thu 28 Nov, 00:00–05:00".
    private func nightTitle(_ s: BudgetSettings) -> String {
        guard let hours = s.midnightHours else { return "Tonight" }
        let key = DayMath.upcomingNightKey(now: Date(), hours: hours)
        let date = DayMath.date(forKey: key).map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? ""
        let isNow = key == DayMath.key(for: Date()) && hours.contains(Calendar.current.component(.hour, from: Date()))
        return "\(isNow ? "Now" : "Tonight"), \(date), \(SettingsView.hourLabel(hours.lowerBound))–\(SettingsView.hourLabel(hours.upperBound))"
    }
}

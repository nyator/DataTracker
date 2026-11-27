import SwiftUI
import UIKit

/// MTN's balance code. It's dialled from the Phone app; iOS doesn't let apps
/// read the reply, so the user reads it and types it in.
enum BalanceCheck {
    static let code = "*124#"

    /// Copies the code, then tries to open the Phone app with it. Calls back
    /// with whether the Phone app opened (iOS often refuses * and # in links).
    @MainActor
    static func start(completion: @escaping (Bool) -> Void) {
        UIPasteboard.general.string = code
        guard let url = URL(string: "tel:*124%23") else { completion(false); return }
        UIApplication.shared.open(url) { completion($0) }
    }
}

/// Form rows to correct the bundle from MTN's balance: check the balance,
/// then enter data left (what *124# shows) or data used. Used in Settings and
/// in the dashboard's "Update from MTN" sheet.
struct BalanceUpdateRows: View {
    @EnvironmentObject private var model: DashboardModel
    @State private var enterLeft = true
    @State private var gb: Double?
    @State private var applied = false
    @State private var checkNote: String?

    var body: some View {
        Button {
            BalanceCheck.start { opened in
                checkNote = opened
                    ? "\(BalanceCheck.code) is also copied, in case you need it."
                    : "\(BalanceCheck.code) is copied. Open the Phone app, paste it and call."
            }
        } label: {
            Label("Check balance (\(BalanceCheck.code))", systemImage: "phone.arrow.up.right")
        }
        if let checkNote {
            Text(checkNote).font(.caption).foregroundStyle(.secondary)
        }

        Picker("MTN shows", selection: $enterLeft) {
            Text("Data left").tag(true)
            Text("Data used").tag(false)
        }
        .pickerStyle(.segmented)

        GBField(enterLeft ? "Data left" : "Used so far", value: $gb, placeholder: placeholder)
        if enterLeft, model.midnightBundleLeft > 0 {
            Text("MTN's figure includes your midnight bundle. DataTracker takes off the \(DataFormat.string(model.midnightBundleLeft)) of it that's left.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        // The button appears once there's a value to apply. A disabled grey
        // button here read like placeholder text.
        if let gb {
            Button {
                if enterLeft { model.setBundleLeft(gb: gb) } else { model.setBundleUsed(gb: gb) }
                self.gb = nil
                applied = true
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            } label: {
                Label("Apply: \(enterLeft ? "data left" : "used") \(gb.formatted(.number.precision(.fractionLength(0...2)))) GB",
                      systemImage: "checkmark.circle")
            }
            .disabled(enterLeft && model.snapshot.bundleBytes == 0)
        } else if applied {
            Label("Bundle updated", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }

    private var placeholder: String {
        // Data left is shown the way MTN reports it: main bundle + midnight bundle.
        let bytes = enterLeft ? model.snapshot.bundleRemainingBytes + model.midnightBundleLeft
                              : model.snapshot.bundleUsedBytes
        return String(format: "%.2f", Budget.gb(fromBytes: bytes))
    }
}

/// Sheet opened from the Bundle card: check the balance and correct it.
struct BalanceSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    BalanceUpdateRows()
                } footer: {
                    Text("Tap Check balance, read the data left that MTN shows, and enter it here. Tracking continues from that figure.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.page)
            .navigationTitle("Update from MTN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(.white)
    }
}

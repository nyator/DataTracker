import SwiftUI

/// A round, glassy icon button face (Settings).
struct GlassCircle: View {
    let systemImage: String
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: systemImage)
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.white.opacity(0.12)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
            .contentShape(Circle())
    }
}

/// The figure fonts, as text styles so they follow the user's text size.
enum FigureFont {
    static let hero = Font.system(.largeTitle).weight(.bold)
    static let stat = Font.system(.title3).weight(.medium)
}

extension View {
    /// The dashboard's plain card: a soft panel with a little padding.
    func plainCard() -> some View {
        self
            .padding(Theme.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

/// "Used so far  [ 12.5 ] GB": a label, a number field and its unit on one line.
/// The unit is fixed-size so it never wraps under the field.
struct GBField: View {
    let title: String
    let placeholder: String
    @Binding var value: Double?

    init(_ title: String, value: Binding<Double?>, placeholder: String = "0") {
        self.title = title
        self.placeholder = placeholder
        _value = value
    }

    init(_ title: String, value: Binding<Double>, placeholder: String = "0") {
        self.init(title, value: Binding<Double?>(get: { value.wrappedValue },
                                                  set: { value.wrappedValue = $0 ?? 0 }),
                  placeholder: placeholder)
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 12)
            TextField(placeholder, value: $value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
            Text("GB")
                .foregroundStyle(.secondary)
                .fixedSize()
        }
    }
}

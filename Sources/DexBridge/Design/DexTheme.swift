import SwiftUI

enum DexTheme {
    static let canvas = Color(red: 0.027, green: 0.043, blue: 0.078)        // #070B14
    static let surface = Color(red: 0.055, green: 0.090, blue: 0.161)       // #0E1729
    static let surfaceElevated = Color(red: 0.078, green: 0.125, blue: 0.220) // #142038
    static let cyan = Color(red: 0.220, green: 0.741, blue: 0.973)          // #38BDF8
    static let sapphire = Color(red: 0.145, green: 0.388, blue: 0.922)      // #2563EB
    static let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)       // #10B981
    static let amber = Color(red: 0.961, green: 0.620, blue: 0.043)         // #F59E0B
    static let coral = Color(red: 0.937, green: 0.267, blue: 0.267)         // #EF4444
    static let border = cyan.opacity(0.22)
    static let borderSubtle = Color.white.opacity(0.08)

    static let primaryGradient = LinearGradient(
        colors: [cyan, sapphire],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let dangerGradient = LinearGradient(
        colors: [coral, Color(red: 0.72, green: 0.11, blue: 0.11)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct DexCard<Content: View>: View {
    var isHighlighted: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(12)
            .background(DexTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isHighlighted ? DexTheme.cyan : DexTheme.border, lineWidth: isHighlighted ? 1.5 : 1)
            )
    }
}

struct DexSectionHeader: View {
    let title: String
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1)
                .fill(DexTheme.cyan)
                .frame(width: 3, height: 11)
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DexTheme.cyan)
            }
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.65))
                .tracking(0.8)
            Spacer()
        }
    }
}

struct DexTileButton: View {
    let title: String
    let icon: String
    var isActive: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isActive ? DexTheme.cyan : .white.opacity(0.9))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                isActive ? DexTheme.cyan.opacity(0.16) : DexTheme.surfaceElevated,
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isActive ? DexTheme.cyan.opacity(0.55) : DexTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.42 : 1.0)
    }
}

struct DexPrimaryButtonStyle: ButtonStyle {
    var gradient: LinearGradient = DexTheme.primaryGradient

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(.white.opacity(0.18), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
    }
}

struct DexToggleChip: View {
    let title: String
    let icon: String
    @Binding var isOn: Bool
    var activeColor: Color = DexTheme.cyan
    var isDisabled: Bool = false

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isOn ? activeColor : .white.opacity(0.55))
                    .frame(width: 14)
                Text(title)
                    .font(.system(size: 11, weight: isOn ? .semibold : .medium))
                    .foregroundStyle(isOn ? .white : .white.opacity(0.65))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Circle()
                    .fill(isOn ? activeColor : Color.white.opacity(0.15))
                    .frame(width: 6, height: 6)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                isOn ? activeColor.opacity(0.14) : DexTheme.surfaceElevated,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isOn ? activeColor.opacity(0.55) : DexTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.42 : 1.0)
    }
}

struct DexMetricPill: View {
    let icon: String
    let value: String
    var color: Color = DexTheme.cyan

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(DexTheme.surfaceElevated, in: Capsule())
        .overlay(Capsule().stroke(DexTheme.borderSubtle, lineWidth: 1))
    }
}

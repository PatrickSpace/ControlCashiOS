import SwiftUI

struct ControlCashBackground: View {
    var body: some View {
        LinearGradient(
            colors: [.controlBackgroundStart, .controlBackgroundEnd],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(alignment: .topTrailing) {
            Circle()
                .fill(Color.controlAccent.opacity(0.18))
                .frame(width: 280, height: 280)
                .blur(radius: 52)
                .offset(x: 88, y: -112)
        }
        .ignoresSafeArea()
    }
}

struct ControlPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .background(Color.controlPanel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.controlAccent.opacity(0.18), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 12)
    }
}

struct SummaryMetricCard: View {
    let title: String
    let value: String
    var caption: String?
    let systemName: String
    let tint: Color

    var body: some View {
        ControlPanel {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.68))

                    Text(value)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    if let caption {
                        Text(caption)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.58))
                    }
                }

                Spacer(minLength: 6)
                RoundedIcon(systemName: systemName, color: tint, size: 40)
            }
        }
    }
}


struct RoundedIcon: View {
    let systemName: String
    let color: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

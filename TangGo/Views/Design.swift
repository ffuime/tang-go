import SwiftUI

// MARK: - 色

enum Palette {
    static let colors: [Color] = [.blue, .indigo, .purple, .pink, .red, .orange, .green, .teal]

    static func color(_ index: Int) -> Color {
        let n = colors.count
        return colors[((index % n) + n) % n]
    }
}

// MARK: - Liquid Glass（iOS 26）と、それ以前の代わり

extension View {
    /// 丸いガラス。tint を指定すると色付き
    @ViewBuilder
    func glassCircle(tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: .circle)
            } else {
                self.glassEffect(.regular.interactive(), in: .circle)
            }
        } else {
            if let tint {
                self.background(tint.gradient, in: Circle())
                    .shadow(color: tint.opacity(0.35), radius: 12, y: 6)
            } else {
                self.background(.regularMaterial, in: Circle())
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            }
        }
    }

    /// カプセル型のガラス
    @ViewBuilder
    func glassCapsule(tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
            } else {
                self.glassEffect(.regular.interactive(), in: .capsule)
            }
        } else {
            if let tint {
                self.background(tint.gradient, in: Capsule())
                    .shadow(color: tint.opacity(0.3), radius: 10, y: 5)
            } else {
                self.background(.regularMaterial, in: Capsule())
            }
        }
    }

    /// 角丸のガラス
    @ViewBuilder
    func glassRounded(_ radius: CGFloat = 22, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint), in: .rect(cornerRadius: radius))
            } else {
                self.glassEffect(.regular, in: .rect(cornerRadius: radius))
            }
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }

    @ViewBuilder
    func primaryButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func secondaryButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    /// 普通のカード面
    func surface(_ radius: CGFloat = 22) -> some View {
        self.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - 右下・左下の大きいボタン

struct FloatingActionButton: View {
    let systemImage: String
    let tint: Color
    let label: String
    let action: () -> Void

    @State private var tapped = 0

    var body: some View {
        Button {
            tapped += 1
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 66, height: 66)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle(tint: tint)
        .sensoryFeedback(.impact(weight: .medium), trigger: tapped)
        .accessibilityLabel(label)
    }
}

// MARK: - 後ろに続く語のラベル

enum Followers {
    /// よく使うもの
    static let presets: [String] = ["do", "doing", "to do", "done", "名詞", "形容詞", "副詞", "人", "物", "that節", "A", "B"]
}

struct FollowerChips: View {
    let followers: [String]
    var size: Font = .subheadline

    var body: some View {
        if !followers.isEmpty {
            HStack(spacing: 6) {
                Text("+")
                    .font(size.weight(.bold))
                    .foregroundStyle(.secondary)
                ForEach(followers, id: \.self) { f in
                    Text(f)
                        .font(size.weight(.semibold))
                        .italic(f.allSatisfy(\.isASCII))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }
}

// MARK: - 折り返して並べるレイアウト

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var alignment: HorizontalAlignment = .center

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = arrange(subviews: subviews, maxWidth: maxWidth)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews: subviews, maxWidth: bounds.width)
        var y = bounds.minY
        for row in rows {
            var x: CGFloat
            switch alignment {
            case .leading: x = bounds.minX
            case .trailing: x = bounds.maxX - row.width
            default: x = bounds.minX + (bounds.width - row.width) / 2
            }
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(subviews: Subviews, maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > maxWidth && !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(i)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - 進み具合の輪

struct ProgressRing: View {
    let value: Double
    var color: Color = .green
    var lineWidth: CGFloat = 6

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, value)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

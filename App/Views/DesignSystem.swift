import SwiftUI
import OpenWrtKit
import UIKit

// These tokens are copied from the approved HTML prototype, including dark mode.
enum AppPalette {
    // The accent ramp follows the user's theme (package M; the
    // catalog lives in the kit as AppThemeCatalog). Every other
    // token is theme-independent: neutrals and the semantic status
    // colors below stay fixed across themes, the platform
    // convention. Call sites keep reading AppPalette.accent &c. —
    // only the ramp's source changed.
    static var accent: Color { themedColor { ($0.accent.accentLight, $0.accent.accentDark) } }
    static var accentStrong: Color { themedColor { ($0.accent.accentStrongLight, $0.accent.accentStrongDark) } }
    static var accentSoft: Color { themedColor { ($0.accent.accentSoftLight, $0.accent.accentSoftDark) } }
    static let canvas = color(0xF3F4F5, 0x111719)
    static let surface = color(0xFFFFFF, 0x1C2426)
    static let text = color(0x191E20, 0xEFF3F3)
    static let muted = color(0x5E696C, 0xADB9BA)
    static let line = color(0xE4E8E9, 0x303B3D)
    static let green = color(0x25734B, 0x91D1A9)
    static let greenSoft = color(0xEAF5ED, 0x1C3627)
    static let orange = color(0x855A12, 0xEDC77F)
    static let orangeSoft = color(0xFAF0DC, 0x382D1B)
    static let red = color(0xB52F35, 0xF19A9C)
    static let redSoft = color(0xFBEAEA, 0x3A1F22)
    static let blue = color(0x32699C, 0xA5C7EB)
    static let blueSoft = color(0xEAF1F8, 0x222F3A)

    /// The text token as a UIColor, for the UIKit surfaces (the
    /// terminal) that cannot take a SwiftUI Color — the pair lives
    /// here, at the palette's one definition site, instead of being
    /// copied as hex into the view (package O).
    static let textUIColor = UIColor { traits in
        uiColor(hex: traits.userInterfaceStyle == .dark ? 0xEFF3F3 : 0x191E20)
    }

    /// A themed accent color. The provider re-reads the current
    /// selection on every resolution, so a theme change needs no
    /// view-tree rebuild (which would reset navigation, tab and
    /// app-lock state): the next redraw — a data refresh, a tab
    /// switch, a light/dark flip — paints the new theme, exactly
    /// how the light/dark pairs below already propagate.
    private static func themedColor(_ ramp: @escaping (AppThemeDefinition) -> (light: UInt32, dark: UInt32)) -> Color {
        Color(uiColor: UIColor { traits in
            let pair = ramp(AppThemeCatalog.definition(for: AppThemeSelection.current))
            return uiColor(hex: traits.userInterfaceStyle == .dark ? pair.dark : pair.light)
        })
    }

    /// One theme's own accent pair, independent of the current
    /// selection — the theme picker's swatches.
    static func swatchColor(for theme: AppThemeDefinition) -> Color {
        color(theme.accent.accentLight, theme.accent.accentDark)
    }

    private static func uiColor(hex: UInt32) -> UIColor {
        UIColor(red: Double((hex >> 16) & 255) / 255,
                green: Double((hex >> 8) & 255) / 255,
                blue: Double(hex & 255) / 255, alpha: 1)
    }

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            uiColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

enum AppTypography {
    static let display: Font = .system(.title, weight: .semibold)
    static let title: Font = .system(.title2, weight: .semibold)
    static let navigation: Font = .system(.body, weight: .semibold)
    static let reading: Font = .callout
    static let row: Font = .subheadline
    static let rowTitle: Font = .system(.subheadline, weight: .medium)
    static let secondary: Font = .footnote
    static let metadata: Font = .caption
    static let chrome: Font = .caption2
}

enum AppMotion {
    static let snappy: Animation = .spring(response: 0.28, dampingFraction: 0.86)
    static let smooth: Animation = .spring(response: 0.36, dampingFraction: 0.90)

    static func resolve(_ animation: Animation = snappy, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    static func perform(_ reduceMotion: Bool, _ animation: Animation = snappy, _ body: () -> Void) {
        if reduceMotion {
            body()
        } else {
            withAnimation(animation, body)
        }
    }
}

@MainActor
enum AppHaptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

struct AppBrandIcon: View {
    let size: CGFloat

    var body: some View {
        Image("BrandIcon")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }
}

struct AppPage<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var setup = false
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !title.isEmpty {
                    VStack(alignment: .leading, spacing: setup ? AppSpacing.md : AppSpacing.xs) {
                        Text(L10n.key(title)).font(AppTypography.title).accessibilityAddTraits(.isHeader)
                        if let subtitle {
                            Text(L10n.key(subtitle))
                                .font(setup ? AppTypography.reading : AppTypography.secondary)
                                .foregroundStyle(AppPalette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .lineSpacing(setup ? 4 : 1)
                        }
                    }
                    .padding(.top, setup ? AppSpacing.lg : AppSpacing.xs)
                    .padding(.bottom, setup ? AppSpacing.xl : AppSpacing.lg)
                }
                content
            }
            .padding(.horizontal, setup ? AppSpacing.xl : AppSpacing.lg)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(AppPalette.canvas.ignoresSafeArea())
        .foregroundStyle(AppPalette.text)
        .scrollDismissesKeyboard(.interactively)
    }
}

struct AppSection<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            if !title.isEmpty {
                Text(L10n.key(title)).font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppPalette.muted)
                    .padding(.horizontal, AppSpacing.sm)
                    .accessibilityAddTraits(.isHeader)
            }
            content
            if let note {
                Text(L10n.key(note)).font(AppTypography.secondary)
                    .foregroundStyle(AppPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, AppSpacing.sm)
            }
        }
        .padding(.top, AppSpacing.xl)
    }
}

struct AppGroup<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
    }
}

struct AppDivider: View {
    var inset: CGFloat = 48
    var body: some View {
        Rectangle().fill(AppPalette.line).frame(height: 0.5).padding(.leading, inset)
    }
}

struct AppRow: View {
    let title: String
    var detail: String? = nil
    var symbol: String? = nil
    var value: String? = nil
    var badge: String? = nil
    var chevron = false
    var destructive = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28

    var body: some View {
        HStack(spacing: AppSpacing.md) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 19))
                    .foregroundStyle(destructive ? AppPalette.red : AppPalette.muted)
                    .frame(width: iconWidth, height: iconWidth).accessibilityHidden(true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AppSpacing.md) { copy; trailing }
                VStack(alignment: .leading, spacing: AppSpacing.xs) { copy; trailing }
            }
            if chevron {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppPalette.muted).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 48)
        .padding(.horizontal, AppSpacing.md).padding(.vertical, AppSpacing.sm)
        .contentShape(Rectangle())
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L10n.key(title)).font(AppTypography.rowTitle)
                .foregroundStyle(destructive ? AppPalette.red : AppPalette.text)
            if let detail {
                Text(L10n.key(detail)).font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var trailing: some View {
        if let value {
            Text(value).font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                .monospacedDigit().fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        if let badge { StatusBadge(title: badge) }
    }
}

struct StatusBadge: View {
    let title: String
    var good = false
    var body: some View {
        // Package P, same rule as GradeChip: the ground is always
        // neutral, and the good state reads from a small green dot
        // plus its label — a status color never fills the badge.
        HStack(spacing: 5) {
            if good {
                Circle().fill(AppPalette.green).frame(width: 7, height: 7)
                    .accessibilityHidden(true)
            }
            Text(L10n.key(title)).font(AppTypography.metadata.weight(.medium))
        }
        .foregroundStyle(good ? AppPalette.green : AppPalette.muted)
        .padding(.horizontal, AppSpacing.sm).padding(.vertical, AppSpacing.xs)
        .background(AppPalette.canvas, in: RoundedRectangle(cornerRadius: AppRadius.sm, style: .continuous))
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct AppPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.reading.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(colorScheme == .dark ? AppPalette.canvas : .white)
            .background(AppPalette.accent.opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.45),
                        in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(AppMotion.resolve(AppMotion.snappy, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

struct AppSecondaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(AppTypography.reading.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(AppPalette.accentStrong)
            .background(AppPalette.surface.opacity(configuration.isPressed ? 0.7 : 1),
                        in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppPalette.line, lineWidth: 0.5))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(AppMotion.resolve(AppMotion.snappy, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

struct AppSearchField: View {
    let prompt: String
    @Binding var text: String
    var identifier = "searchField"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(AppPalette.muted)
                .accessibilityHidden(true)
            TextField(prompt, text: $text,
                      prompt: Text(verbatim: prompt).foregroundStyle(AppPalette.muted))
                .font(AppTypography.reading)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button {
                    AppHaptics.selection()
                    AppMotion.perform(reduceMotion) { text = "" }
                } label: { Image(systemName: "xmark.circle.fill") }
                    .foregroundStyle(AppPalette.muted).frame(width: 44, height: 44)
                    .accessibilityLabel("清除搜索")
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, AppSpacing.md).frame(minHeight: 44)
        .background(AppPalette.line.opacity(0.65), in: RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
        .animation(AppMotion.resolve(AppMotion.snappy, reduceMotion: reduceMotion), value: text.isEmpty)
    }
}

struct FilterButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Button {
            AppHaptics.selection()
            AppMotion.perform(reduceMotion, AppMotion.snappy, action)
        } label: {
            Text(L10n.key(title)).font(AppTypography.secondary.weight(selected ? .semibold : .medium))
                .padding(.horizontal, 12).frame(minHeight: 44)
                .foregroundStyle(selected ? AppPalette.accentStrong : AppPalette.muted)
                .background(selected ? AppPalette.accentSoft : AppPalette.line.opacity(0.45),
                            in: Capsule())
        }
        .buttonStyle(.plain)
        .animation(AppMotion.resolve(AppMotion.snappy, reduceMotion: reduceMotion), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ReadStatus: View {
    @Environment(RouterStore.self) private var store
    let updatedAt: Date?
    let error: String?
    var retry: (() -> Void)? = nil
    var loading: Bool? = nil

    var body: some View {
        if let error {
            VStack(alignment: .leading, spacing: 8) {
                Label(error, systemImage: "exclamationmark.triangle")
                if let updatedAt {
                    Text("已有数据读取时间 · \(updatedAt.formatted(date: .omitted, time: .shortened))")
                }
                Button("重新读取") {
                    AppHaptics.light()
                    if let retry { retry() }
                    else { Task { await store.refresh() } }
                }.disabled(loading ?? store.isRefreshing)
            }
            .font(AppTypography.secondary).foregroundStyle(AppPalette.orange)
            .padding(AppSpacing.md).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppPalette.orangeSoft, in: RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
            .padding(.bottom, AppSpacing.md)
        } else if (loading ?? store.isRefreshing) && updatedAt == nil {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) { ProgressView(); Text("正在读取路由器信息…") }
                    .font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                SkeletonGroup(rows: 3)
            }
            .padding(.bottom, 12)
        }
        if let storageError = store.storageError {
            Text(storageError).font(AppTypography.secondary).foregroundStyle(AppPalette.orange)
                .padding(.bottom, 12)
        }
    }
}

struct RootPageHeader: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var showingRouterPicker: Bool
    @State private var showingSearch = false

    var body: some View {
        HStack(spacing: 8) {
            Button {
                AppHaptics.selection()
                showingRouterPicker = true
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "wifi.router").font(.system(size: 20))
                        .foregroundStyle(AppPalette.accent)
                        .frame(width: 36, height: 36)
                        .background(AppPalette.accentSoft, in: RoundedRectangle(cornerRadius: 11))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.activeProfile?.name ?? "未连接")
                            .font(AppTypography.secondary.weight(.semibold)).foregroundStyle(AppPalette.text)
                        Text(store.activeProfile?.address ?? "")
                            .font(AppTypography.metadata).foregroundStyle(AppPalette.muted).lineLimit(1)
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9)).foregroundStyle(AppPalette.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 48)
            }
            .buttonStyle(.plain).accessibilityLabel("切换或添加路由器").disabled(store.isMutating || store.pendingConfiguration != nil)
            Spacer(minLength: 0)
            Button {
                AppHaptics.light()
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 19))
                    .symbolEffect(.rotate, isActive: store.isRefreshing && !reduceMotion)
                    .frame(width: 44, height: 44)
            }
            .disabled(store.isRefreshing).accessibilityLabel("刷新路由器状态")
            Button {
                AppHaptics.selection()
                showingSearch = true
            } label: {
                Image(systemName: "magnifyingglass").font(.system(size: 19)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("搜索管理功能")
        }
        .padding(.horizontal, AppSpacing.lg).frame(minHeight: 56)
        .foregroundStyle(AppPalette.accent).background(AppPalette.canvas)
        .sheet(isPresented: $showingSearch) { ManagementSearchView().presentationDragIndicator(.visible) }
    }
}

struct ManagementSearchView: View {
    @Environment(RouterStore.self) private var store
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var results: [PageDescriptor] {
        let all = store.tabs.flatMap(\.pages)
        guard !query.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            AppPage(title: "搜索", subtitle: "在已发现的管理页面中查找") {
                AppSearchField(prompt: "无线、接口、防火墙…", text: $query)
                AppSection(title: "页面") {
                    AppGroup {
                        if results.isEmpty {
                            AppRow(title: "没有匹配的页面", detail: "这台路由器未发现对应功能，或发现尚未完成。")
                        } else {
                            ForEach(results) { page in
                                NavigationLink {
                                    PageDestination(page: page)
                                } label: {
                                    AppRow(title: page.title,
                                           detail: page.tab.title + (page.isGenericFallback ? L10n.string(" · 通用页") : ""),
                                           chevron: true)
                                }
                                .buttonStyle(.plain)
                                if page.id != results.last?.id { AppDivider(inset: 12) }
                            }
                        }
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
        }
    }
}

extension View {
    func appDetailStyle(_ title: String) -> some View {
        self.navigationTitle(L10n.key(title)).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(AppPalette.canvas, for: .navigationBar)
    }
}

struct AppRootPage<Content: View>: View {
    @Environment(RouterStore.self) private var store
    @Binding var showingRouterPicker: Bool
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            RootPageHeader(showingRouterPicker: $showingRouterPicker)
            AppPage(title: title, subtitle: subtitle) { content }
                .refreshable { await store.refresh() }
        }
        .background(AppPalette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

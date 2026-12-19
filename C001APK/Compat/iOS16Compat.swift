import SwiftUI
import UIKit

// MARK: - iOS 16 兼容层
//
// 该文件为 S001 在 iOS 16 上运行提供降级实现。
// 用 Xcode 26 (iOS 26 SDK) 编译，deployment target 为 iOS 16.0，
// 所有 iOS 17+/18+/26 专有 API 通过 `if #available` 在运行时分流：
//   - 新系统走原生效果
//   - iOS 16 走降级实现（视觉简化，功能保留）

// MARK: - Liquid Glass (iOS 26) 降级为毛玻璃

/// 通用玻璃材质。iOS 26 用原生液态玻璃，低版本用 ultraThinMaterial + 描边。
@ViewBuilder
nonisolated func compatGlass<Content: View, S: Shape>(
    _ content: Content,
    shape: S,
    interactive: Bool = false,
    tint: Color? = nil
) -> some View {
    if #available(iOS 26, *) {
        if let tint {
            content.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else if interactive {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content.glassEffect(.regular, in: shape)
        }
    } else {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint {
                        shape.fill(tint.opacity(0.24))
                    }
                }
            }
            .clipShape(shape)
            .overlay {
                shape.stroke(Color.primary.opacity(interactive ? 0.14 : 0.08), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    /// 胶囊形（对应 `.glassEffect(_, in: .capsule)`）
    @ViewBuilder
    nonisolated func compatGlassCapsule(interactive: Bool = false, tint: Color? = nil) -> some View {
        compatGlass(self, shape: Capsule(), interactive: interactive, tint: tint)
    }

    /// 圆形（对应 `.glassEffect(_, in: .circle)`）
    @ViewBuilder
    nonisolated func compatGlassCircle(interactive: Bool = false) -> some View {
        compatGlass(self, shape: Circle(), interactive: interactive)
    }

    /// 任意形状（对应 `.glassEffect(_, in: someShape)`）
    @ViewBuilder
    nonisolated func compatGlassShape<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        compatGlass(self, shape: shape, interactive: interactive)
    }
}

// MARK: - GlassEffectContainer (iOS 26) 降级为普通容器

@MainActor
struct CompatGlassContainer<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    init(spacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            Group { content }
        }
    }
}

// MARK: - ContentUnavailableView (iOS 17) 降级

/// 空状态视图。支持 convenience / builder / .search 三种调用形态。
struct CompatContentUnavailableView: View {
    let title: String
    let systemImage: String
    let description: String?
    let actions: (() -> AnyView)?

    init(
        _ title: String,
        systemImage: String,
        description: String? = nil,
        actions: (() -> AnyView)? = nil
    ) {
        self.title = title
        self.systemImage = systemImage
        self.description = description
        self.actions = actions
    }

    var body: some View {
        if #available(iOS 17, *) {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            } description: {
                if let description { Text(description) }
            } actions: {
                if let actions { actions() }
            }
        } else {
            VStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.title3.weight(.semibold))
                if let description {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if let actions {
                    actions()
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - scrollTargetBehavior / scrollTargetLayout (iOS 17) 降级

enum CompatScrollTargetBehavior {
    case paging
    case viewAligned
}

extension View {
    @ViewBuilder
    func compatScrollTargetBehavior(_ behavior: CompatScrollTargetBehavior) -> some View {
        if #available(iOS 17, *) {
            switch behavior {
            case .paging: self.scrollTargetBehavior(.paging)
            case .viewAligned: self.scrollTargetBehavior(.viewAligned)
            }
        } else {
            switch behavior {
            case .paging:
                self.background(CompatPagingScrollViewEnabler())
            case .viewAligned:
                self
            }
        }
    }
}

extension View {
    @ViewBuilder
    func compatScrollTargetLayout() -> some View {
        if #available(iOS 17, *) {
            self.scrollTargetLayout()
        } else {
            self
        }
    }
}

// MARK: - containerRelativeFrame (iOS 17) 降级

extension View {
    @ViewBuilder
    func compatContainerRelativeFrameHorizontal() -> some View {
        if #available(iOS 17, *) {
            self.containerRelativeFrame(.horizontal)
        } else {
            self.frame(width: UIScreen.main.bounds.width)
        }
    }
}


// MARK: - ContentUnavailableView builder 形态降级

/// 对应 `ContentUnavailableView { label } description: {} actions: {}` 的调用形态。
struct CompatContentUnavailableViewBuilder<LabelContent: View, DescriptionContent: View, ActionsContent: View>: View {
    let label: LabelContent
    let description: DescriptionContent
    let actions: ActionsContent

    init(
        @ViewBuilder label: () -> LabelContent,
        @ViewBuilder description: () -> DescriptionContent,
        @ViewBuilder actions: () -> ActionsContent
    ) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    init(
        @ViewBuilder label: () -> LabelContent,
        @ViewBuilder description: () -> DescriptionContent
    ) where ActionsContent == EmptyView {
        self.label = label()
        self.description = description()
        self.actions = EmptyView()
    }

    var body: some View {
        if #available(iOS 17, *) {
            ContentUnavailableView {
                label
            } description: {
                description
            } actions: {
                actions
            }
        } else {
            VStack(spacing: 14) {
                label
                description
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                actions
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

extension CompatContentUnavailableView {
    static func search(text: String) -> CompatContentUnavailableView {
        CompatContentUnavailableView(
            text.isEmpty ? "没有搜索结果" : "没有找到“\(text)”",
            systemImage: "magnifyingglass",
            description: "试试其它关键词，或检查拼写。"
        )
    }
}

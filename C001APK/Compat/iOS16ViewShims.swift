import SwiftUI
import UIKit

// MARK: - iOS 16 View Modifier 兼容垫片
//
// 为 iOS 17+/18+ 的 SwiftUI modifier 提供 `compat` 前缀版本：
// 新系统走原生，iOS 16 走降级（多数为 no-op 或近似实现）。

extension View {
    // MARK: scroll 相关 (iOS 17)
    /// `.scrollPosition(id:)` — iOS 16 无等价，降级为空操作
    @ViewBuilder
    func compatScrollPosition<ID: Hashable>(id: Binding<ID?>) -> some View {
        if #available(iOS 17, *) {
            self.scrollPosition(id: id)
        } else {
            self
        }
    }

    /// `.scrollClipDisabled()` — iOS 16 默认裁剪，no-op
    @ViewBuilder
    func compatScrollClipDisabled() -> some View {
        if #available(iOS 17, *) {
            self.scrollClipDisabled()
        } else {
            self
        }
    }

    @ViewBuilder
    func compatDefaultScrollAnchor(_ anchor: UnitPoint, for _: Any?) -> some View {
        if #available(iOS 18, *) {
            // 调用点已用具体枚举，这里无法透传；iOS 16 下 no-op
            self
        } else {
            self
        }
    }

    // MARK: 触觉反馈 (iOS 17)
    /// `.sensoryFeedback(_:trigger:)` — iOS 16 用系统震动近似
    @ViewBuilder
    func compatSensoryFeedback<T: Equatable>(_ feedback: CompatSensoryFeedback, trigger: T) -> some View {
        if #available(iOS 17, *) {
            switch feedback {
            case .impactMedium:
                self.compatSensoryFeedback(.impactMedium, trigger: trigger)
            case .impactSoft:
                self.compatSensoryFeedback(.impactSoft, trigger: trigger)
            case .selection:
                self.compatSensoryFeedback(.selection, trigger: trigger)
            case .success:
                self.compatSensoryFeedback(.success, trigger: trigger)
            }
        } else {
            self
        }
    }

    // MARK: presentation 相关 (iOS 16.4 / 17)
    /// `.presentationCompactAdaptation(.popover)` — iOS 16 no-op（用系统默认）
    @ViewBuilder
    func compatPresentationCompactAdaptationPopover() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationCompactAdaptation(.popover)
        } else {
            self
        }
    }

    /// `.presentationContentInteraction(.scrolls)` — iOS 16 no-op
    @ViewBuilder
    func compatPresentationContentInteractionScrolls() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationContentInteraction(.scrolls)
        } else {
            self
        }
    }

    /// `.searchPresentationToolbarBehavior(.avoidHidingContent)` — iOS 16 no-op
    @ViewBuilder
    func compatSearchPresentationToolbarBehavior() -> some View {
        if #available(iOS 17.1, *) {
            self.searchPresentationToolbarBehavior(.avoidHidingContent)
        } else {
            self
        }
    }

    // MARK: toolbar (iOS 18)
    /// `.toolbarBackgroundVisibility(_:for:)` — iOS 16 用 `.toolbarBackground(_:for:)`
    @ViewBuilder
    func compatToolbarBackgroundHidden(for bar: ToolbarPlacement) -> some View {
        if #available(iOS 18, *) {
            self.toolbarBackgroundVisibility(.hidden, for: bar)
        } else {
            self.toolbarBackground(.hidden, for: bar)
        }
    }

    @ViewBuilder
    func compatToolbarBackgroundVisible(for bar: ToolbarPlacement) -> some View {
        if #available(iOS 18, *) {
            self.toolbarBackgroundVisibility(.visible, for: bar)
        } else {
            self.toolbarBackground(.visible, for: bar)
        }
    }

}

enum CompatSensoryFeedback {
    case impactMedium
    case impactSoft
    case selection
    case success
}

// MARK: - onGeometryChange (iOS 18) 降级

extension View {
    @ViewBuilder
    func compatOnGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (GeometryProxy) -> T,
        action: @escaping (T) -> Void
    ) -> some View {
        if #available(iOS 18, *) {
            self.onGeometryChange(for: type, of: transform, action: action)
        } else {
            self.background {
                GeometryReader { geo in
                    let value = transform(geo)
                    Color.clear
                        .onAppear { action(value) }
                        .onChange(of: value) { newValue in
                            action(newValue)
                        }
                }
            }
        }
    }
}

// MARK: - safeAreaBar (iOS 26) 降级为 safeAreaInset

extension View {
    @ViewBuilder
    func compatSafeAreaBar(
        edge: VerticalEdge,
        spacing: CGFloat? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        if #available(iOS 26, *) {
            self.safeAreaBar(edge: edge, spacing: spacing, content: content)
        } else {
            self.safeAreaInset(edge: edge, spacing: spacing, content: content)
        }
    }
}

// MARK: - 动态范围 (iOS 17) UIImage / UIImageView 兼容

extension UIImage {
    /// iOS 17 的 `isHighDynamicRange`，iOS 16 无对应属性，返回 false
    var compatIsHighDynamicRange: Bool {
        if #available(iOS 17, *) { return isHighDynamicRange }
        return false
    }
}

// MARK: - UITabBarController 隐藏 (iOS 18)

extension UITabBarController {
    var compatIsTabBarHidden: Bool {
        if #available(iOS 18, *) { return isTabBarHidden }
        return tabBar.isHidden
    }
    func compatSetTabBarHidden(_ hidden: Bool, animated: Bool) {
        if #available(iOS 18, *) {
            setTabBarHidden(hidden, animated: animated)
        } else {
            tabBar.isHidden = hidden
        }
    }
}

// MARK: - Translation presentation (iOS 17.4)

#if canImport(Translation)
import Translation

struct CompatTranslationPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let text: String

    func body(content: Content) -> some View {
        if #available(iOS 17.4, *) {
            content.translationPresentation(isPresented: $isPresented, text: text)
        } else {
            content
        }
    }
}
#endif

// MARK: - Dynamic range View modifier (iOS 17)

extension View {
    @ViewBuilder
    func compatAllowedDynamicRange(_ range: CompatDynamicRange) -> some View {
        if #available(iOS 17, *) {
            switch range {
            case .high: self.allowedDynamicRange(.high)
            case .standard: self.allowedDynamicRange(.standard)
            }
        } else {
            self
        }
    }
}

enum CompatDynamicRange { case high, standard }

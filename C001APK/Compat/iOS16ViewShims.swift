import SwiftUI
import UIKit

// MARK: - iOS 16 View Modifier 兼容垫片
//
// 为 iOS 17+/18+ 的 SwiftUI modifier 提供 `compat` 前缀版本：
// 新系统走原生，iOS 16 走降级（多数为 no-op 或近似实现）。

extension View {
    // MARK: scroll 相关 (iOS 17)
    /// `.scrollPosition(id:)` — iOS 16 无 items 时降级为空操作
    @ViewBuilder
    func compatScrollPosition<ID: Hashable>(id: Binding<ID?>) -> some View {
        if #available(iOS 17, *) {
            self.scrollPosition(id: id)
        } else {
            self
        }
    }

    /// `.scrollPosition(id:)` 带有序 items 的完整 iOS 16 分页双向同步实现
    @ViewBuilder
    func compatScrollPosition<ID: Hashable>(id: Binding<ID?>, items: [ID]) -> some View {
        if #available(iOS 17, *) {
            self.scrollPosition(id: id)
        } else {
            self.background(CompatPagerScrollBridge(selection: id, items: items))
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
    /// `.sensoryFeedback(_:trigger:)` — iOS 17+ 走原生，iOS 16 用 UIFeedbackGenerator
    @ViewBuilder
    func compatSensoryFeedback<T: Equatable>(_ feedback: CompatSensoryFeedback, trigger: T) -> some View {
        if #available(iOS 17, *) {
            switch feedback {
            case .impactMedium:
                self.sensoryFeedback(.impact(weight: .medium), trigger: trigger)
            case .impactSoft:
                self.sensoryFeedback(.impact(flexibility: .soft), trigger: trigger)
            case .selection:
                self.sensoryFeedback(.selection, trigger: trigger)
            case .success:
                self.sensoryFeedback(.success, trigger: trigger)
            }
        } else {
            self.onChange(of: trigger) { _ in
                CompatHaptics.trigger(feedback)
            }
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
                        .onAppear {
                            DispatchQueue.main.async { action(value) }
                        }
                        .onChange(of: value) { newValue in
                            DispatchQueue.main.async { action(newValue) }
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

// MARK: - iOS 16 UIScrollView 分页与双向位置同步桥接

@MainActor
private func compatFindHorizontalScrollView(from view: UIView) -> UIScrollView? {
    var cursor: UIView? = view.superview
    while let current = cursor {
        if let sv = current as? UIScrollView {
            return sv
        }
        for sub in current.subviews {
            if let sv = sub as? UIScrollView, sv.frame.width > 100 {
                return sv
            }
        }
        cursor = current.superview
    }
    return nil
}

@MainActor
struct CompatPagingScrollViewEnabler: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            if let sv = compatFindHorizontalScrollView(from: uiView), !sv.isPagingEnabled {
                sv.isPagingEnabled = true
            }
        }
    }
}

@MainActor
private struct CompatPagerScrollBridge<ID: Hashable>: UIViewRepresentable {
    @Binding var selection: ID?
    let items: [ID]

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection, items: items)
    }

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.selection = $selection
        context.coordinator.items = items
        DispatchQueue.main.async {
            context.coordinator.attachAndSync(from: uiView)
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var selection: Binding<ID?>
        var items: [ID]
        private weak var scrollView: UIScrollView?
        private var offsetObs: NSKeyValueObservation?
        private var lastAppliedSelection: ID?
        private var didInitialAlign = false
        private var isProgrammaticScroll = false

        init(selection: Binding<ID?>, items: [ID]) {
            self.selection = selection
            self.items = items
        }

        func attachAndSync(from view: UIView) {
            if scrollView == nil, let sv = compatFindHorizontalScrollView(from: view) {
                scrollView = sv
                sv.isPagingEnabled = true
                offsetObs = sv.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
                    Task { @MainActor [weak self] in
                        self?.handleOffsetChange(in: sv)
                    }
                }
            }
            guard let sv = scrollView else { return }
            if !sv.isPagingEnabled { sv.isPagingEnabled = true }

            let pageWidth = sv.bounds.width
            guard pageWidth > 1, !items.isEmpty else { return }
            let target = selection.wrappedValue
            if target != lastAppliedSelection || !didInitialAlign {
                lastAppliedSelection = target
                if let target, let idx = items.firstIndex(of: target) {
                    let targetX = CGFloat(idx) * pageWidth
                    if sv.contentSize.width >= targetX + pageWidth - 2 {
                        let animated = didInitialAlign
                        didInitialAlign = true
                        if abs(sv.contentOffset.x - targetX) > 2 {
                            isProgrammaticScroll = true
                            sv.setContentOffset(CGPoint(x: targetX, y: sv.contentOffset.y), animated: animated)
                            DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.35 : 0.05)) { [weak self] in
                                self?.isProgrammaticScroll = false
                            }
                        }
                    }
                } else {
                    didInitialAlign = true
                }
            }
        }

        private func handleOffsetChange(in sv: UIScrollView) {
            guard !isProgrammaticScroll, didInitialAlign else { return }
            let pageWidth = sv.bounds.width
            guard pageWidth > 1, !items.isEmpty else { return }
            let rawPage = Int(round(sv.contentOffset.x / pageWidth))
            let clamped = max(0, min(items.count - 1, rawPage))
            let newID = items[clamped]
            if selection.wrappedValue != newID {
                lastAppliedSelection = newID
                selection.wrappedValue = newID
            }
        }
    }
}

extension View {
    @ViewBuilder
    public func compatScrollEdgeEffectStyleSoftTop() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
        #else
        self
        #endif
    }

    @ViewBuilder
    public func compatScrollEdgeEffectHidden(_ hidden: Bool = true) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectHidden(hidden)
        } else {
            self
        }
        #else
        self
        #endif
    }

    @ViewBuilder
    public func compatOnVerticalScrollMetrics(
        _ action: @escaping (_ oldMetrics: VerticalScrollMetrics, _ newMetrics: VerticalScrollMetrics) -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: VerticalScrollMetrics.self) { geo in
                VerticalScrollMetrics(geometry: geo)
            } action: { oldMetrics, newMetrics in
                action(oldMetrics, newMetrics)
            }
        } else {
            self
        }
    }
}

@MainActor
private enum CompatHaptics {
    private static let impactMedium = UIImpactFeedbackGenerator(style: .medium)
    private static let impactSoft = UIImpactFeedbackGenerator(style: .soft)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()

    static func trigger(_ feedback: CompatSensoryFeedback) {
        switch feedback {
        case .impactMedium:
            impactMedium.impactOccurred()
        case .impactSoft:
            impactSoft.impactOccurred()
        case .selection:
            selection.selectionChanged()
        case .success:
            notification.notificationOccurred(.success)
        }
    }
}

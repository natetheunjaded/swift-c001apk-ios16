import Combine
import SwiftUI
import UIKit

/// Unified horizontal capsule segment strip matching HomeView typography, pill sizing, and Liquid Glass chrome.
public struct FloatingTabStrip<Item: Identifiable & Hashable>: View where Item.ID: Hashable {
    public let items: [Item]
    public let selection: Item?
    public let titleProvider: (Item) -> String
    public var badgeProvider: ((Item) -> Int)?
    public var badgeRevision: Int
    public var onSelect: (Item) -> Void
    public var onReselect: ((Item) -> Void)?

    public init(
        items: [Item],
        selection: Item?,
        titleProvider: @escaping (Item) -> String,
        badgeProvider: ((Item) -> Int)? = nil,
        badgeRevision: Int = 0,
        onSelect: @escaping (Item) -> Void,
        onReselect: ((Item) -> Void)? = nil
    ) {
        self.items = items
        self.selection = selection
        self.titleProvider = titleProvider
        self.badgeProvider = badgeProvider
        self.badgeRevision = badgeRevision
        self.onSelect = onSelect
        self.onReselect = onReselect
    }

    public var body: some View {
        let _ = badgeRevision
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                CompatGlassContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(items) { item in
                            let isSelected = (selection?.id == item.id)
                            let unreadCount = badgeProvider?(item) ?? 0
                            Button {
                                if isSelected {
                                    onReselect?(item)
                                } else {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                        onSelect(item)
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(titleProvider(item))
                                        .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                        .lineLimit(1)
                                    if unreadCount > 0 {
                                        Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                                            .font(.caption2.weight(.bold))
                                            .monospacedDigit()
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.red, in: Capsule())
                                            .foregroundStyle(.white)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .contentShape(Capsule())
                                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                                .compatGlassCapsule(interactive: true)
                            }
                            .buttonStyle(.plain)
                            .contentShape(Capsule())
                            .id(item.id)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .compatScrollClipDisabled()
            .onChange(of: selection?.id) { newID in
                guard let newID else { return }
                withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }
}


private struct ToolbarContainerWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

public extension EnvironmentValues {
    var toolbarContainerWidth: CGFloat? {
        get { self[ToolbarContainerWidthKey.self] }
        set { self[ToolbarContainerWidthKey.self] = newValue }
    }
}

private struct ToolbarContainerWidthReaderModifier: ViewModifier {
    @State private var width: CGFloat?

    func body(content: Content) -> some View {
        content
            .compatOnGeometryChange(for: CGFloat.self) { geo in
                geo.size.width
            } action: { newWidth in
                if newWidth > 0, abs((width ?? 0) - newWidth) > 0.5 {
                    width = newWidth
                }
            }
            .environment(\.toolbarContainerWidth, width)
    }
}

public extension View {
    /// Captures the enclosing container width so top-bar `ToolbarCategoryStrip`s size dynamically
    /// without overflowing into the navigation bar's overflow menu.
    func measureToolbarContainerWidth() -> some View {
        modifier(ToolbarContainerWidthReaderModifier())
    }
}

/// Declarative horizontal space budget for `ToolbarCategoryStrip` based on neighboring bar items.
public struct ToolbarStripBudget: Sendable, Equatable {
    public var hasBackButton: Bool
    public var extraLeadingWidth: CGFloat
    public var trailingIconCount: Int
    public var trailingCustomWidth: CGFloat
    public var iPadMaxCap: CGFloat

    public init(
        hasBackButton: Bool = false,
        extraLeadingWidth: CGFloat = 0,
        trailingIconCount: Int = 0,
        trailingCustomWidth: CGFloat = 0,
        iPadMaxCap: CGFloat = 460
    ) {
        self.hasBackButton = hasBackButton
        self.extraLeadingWidth = extraLeadingWidth
        self.trailingIconCount = trailingIconCount
        self.trailingCustomWidth = trailingCustomWidth
        self.iPadMaxCap = iPadMaxCap
    }

    public func resolvedMaxWidth(forContainerWidth containerWidth: CGFloat) -> CGFloat {
        let hasTrailing = trailingIconCount > 0 || trailingCustomWidth > 0
        // Account for iOS 26 UINavigationBar horizontal margins, glass platter padding,
        // and trailing bar breathing room even when no trailing actions exist.
        let baseChrome: CGFloat = hasTrailing ? 72 : 68
        // Assumes `.minimal` icon-only back pill (~44pt + spacing); custom/leading items use extraLeadingWidth.
        let leadingReserved = (hasBackButton ? 58 : 0) + extraLeadingWidth
        let trailingIconsReserved: CGFloat
        if trailingIconCount <= 0 {
            trailingIconsReserved = 0
        } else {
            trailingIconsReserved = 44 + CGFloat(trailingIconCount - 1) * 50
        }
        let totalOverhead = baseChrome + leadingReserved + trailingIconsReserved + trailingCustomWidth
        return min(iPadMaxCap, max(136, floor(containerWidth - totalOverhead)))
    }
}

private struct MinimalBackButtonModifier: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        content
            .background {
                MinimalBackButtonObserver(isActive: isActive)
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
            }
    }
}

public extension View {
    /// Collapses the pushing screen's back button title to `.minimal` (chevron pill only) while
    /// this view displays a top-bar `ToolbarCategoryStrip`, restoring it on pop so unrelated
    /// destinations keep their native back button label.
    func c001MinimalBackButton(isActive: Bool = true) -> some View {
        modifier(MinimalBackButtonModifier(isActive: isActive))
    }
}

private struct MinimalBackButtonObserver: UIViewControllerRepresentable {
    let isActive: Bool

    func makeUIViewController(context: Context) -> ObserverViewController {
        let controller = ObserverViewController()
        controller.isActive = isActive
        return controller
    }

    func updateUIViewController(_ uiViewController: ObserverViewController, context: Context) {
        uiViewController.isActive = isActive
        uiViewController.reconcile()
    }

    static func dismantleUIViewController(_ uiViewController: ObserverViewController, coordinator: ()) {
        uiViewController.handleDismantle()
    }

    final class ObserverViewController: UIViewController {
        var isActive = true

        private weak var adjustedPreviousVC: UIViewController?
        private var savedDisplayMode: UINavigationItem.BackButtonDisplayMode = .default

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            reconcile()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            reconcile()
        }

        override func viewWillLayoutSubviews() {
            super.viewWillLayoutSubviews()
            reconcile()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            reconcile()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            if !isHostedInNavigationStack() {
                restoreIfNeeded()
            }
        }

        func handleDismantle() {
            restoreIfNeeded()
        }

        func reconcile() {
            guard isActive else {
                restoreIfNeeded()
                return
            }
            guard let host = enclosingNavigationChild(),
                  let nav = host.navigationController,
                  let idx = nav.viewControllers.firstIndex(of: host),
                  idx > 0 else {
                return
            }
            let prevVC = nav.viewControllers[idx - 1]
            if adjustedPreviousVC !== prevVC {
                restoreIfNeeded()
                adjustedPreviousVC = prevVC
                savedDisplayMode = prevVC.navigationItem.backButtonDisplayMode
            }
            if prevVC.navigationItem.backButtonDisplayMode != .minimal {
                prevVC.navigationItem.backButtonDisplayMode = .minimal
                nav.navigationBar.setNeedsLayout()
            }
        }

        private func restoreIfNeeded() {
            guard let prevVC = adjustedPreviousVC else { return }
            if prevVC.navigationItem.backButtonDisplayMode != savedDisplayMode {
                prevVC.navigationItem.backButtonDisplayMode = savedDisplayMode
                prevVC.navigationController?.navigationBar.setNeedsLayout()
            }
            adjustedPreviousVC = nil
        }

        private func enclosingNavigationChild() -> UIViewController? {
            var current: UIViewController? = parent ?? self
            while let candidate = current {
                if candidate.parent is UINavigationController {
                    return candidate
                }
                current = candidate.parent
            }
            return nil
        }

        private func isHostedInNavigationStack() -> Bool {
            guard let host = enclosingNavigationChild(),
                  let nav = host.navigationController else {
                return false
            }
            return nav.viewControllers.contains(host)
        }
    }
}

/// Native top-bar horizontal category strip designed for `ToolbarItem(placement: .topBarLeading)`.
/// Relies on the system iOS 26 navigation bar glass platter for native morphing transitions across Push/Pop.
public struct ToolbarCategoryStrip<Item: Identifiable & Hashable>: View where Item.ID: Hashable {
    public let items: [Item]
    public let selection: Item?
    public let titleProvider: (Item) -> String
    public var badgeProvider: ((Item) -> Int)?
    public var badgeRevision: Int
    public var maxWidth: CGFloat?
    public var budget: ToolbarStripBudget?
    public var onSelect: (Item) -> Void
    public var onReselect: ((Item) -> Void)?

    @Environment(\.toolbarContainerWidth) private var toolbarContainerWidth
    @Namespace private var pillNamespace
    @State private var measuredContentWidth: CGFloat = 0

    public init(
        items: [Item],
        selection: Item?,
        titleProvider: @escaping (Item) -> String,
        badgeProvider: ((Item) -> Int)? = nil,
        badgeRevision: Int = 0,
        maxWidth: CGFloat? = nil,
        budget: ToolbarStripBudget? = nil,
        onSelect: @escaping (Item) -> Void,
        onReselect: ((Item) -> Void)? = nil
    ) {
        self.items = items
        self.selection = selection
        self.titleProvider = titleProvider
        self.badgeProvider = badgeProvider
        self.badgeRevision = badgeRevision
        self.maxWidth = maxWidth
        self.budget = budget
        self.onSelect = onSelect
        self.onReselect = onReselect
    }

    private var effectiveMaxWidth: CGFloat {
        let containerWidth = toolbarContainerWidth ?? Self.fallbackWindowWidth()
        if let budget {
            let budgeted = budget.resolvedMaxWidth(forContainerWidth: containerWidth)
            return maxWidth.map { min($0, budgeted) } ?? budgeted
        }
        return maxWidth ?? 256
    }

    private static func fallbackWindowWidth() -> CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        if let width = activeScene?.keyWindow?.bounds.width, width > 0 {
            return width
        }
        if let width = activeScene?.windows.first?.bounds.width, width > 0 {
            return width
        }
        if let width = activeScene?.screen.bounds.width, width > 0 {
            return width
        }
        return 390
    }

    public var body: some View {
        let _ = badgeRevision
        let maxAllowedWidth = effectiveMaxWidth
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(items) { item in
                        let isSelected = (selection?.id == item.id)
                        let unreadCount = badgeProvider?(item) ?? 0
                        Button {
                            if isSelected {
                                onReselect?(item)
                            } else {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                    onSelect(item)
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(titleProvider(item))
                                    .font(.callout.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? Color(uiColor: .label) : Color(uiColor: .secondaryLabel))
                                    .lineLimit(1)
                                    .fixedSize()
                                if unreadCount > 0 {
                                    Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                                        .font(.caption2.weight(.bold))
                                        .monospacedDigit()
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.red, in: Capsule())
                                        .foregroundStyle(.white)
                                }
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(Color.primary.opacity(0.12))
                                        .matchedGeometryEffect(id: "toolbar-cat-pill", in: pillNamespace)
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(item.id)
                    }
                }
                .animation(.spring(response: 0.24, dampingFraction: 0.85), value: selection?.id)
                .compatOnGeometryChange(for: CGFloat.self) { geo in
                    geo.size.width
                } action: { newWidth in
                    if abs(newWidth - measuredContentWidth) > 0.5 {
                        measuredContentWidth = newWidth
                    }
                }
            }
            .frame(
                width: measuredContentWidth > 0 ? min(max(measuredContentWidth, 64), maxAllowedWidth) : maxAllowedWidth,
                height: 38
            )
            .clipShape(Capsule())
            .onAppear {
                if let id = selection?.id {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
            .onChange(of: selection?.id) { newID in
                guard let newID else { return }
                withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }
}

/// Compact circular avatar + two-line metadata + capsule follow button for collapsed navigation toolbars.
/// Uses positive internal padding so all elements remain strictly inside the iOS 26 UINavigationBar capsule platter.
public struct CollapsedNavEntityToolbar: ToolbarContent {
    public let avatarURL: String
    public let primaryLine: String
    public let secondaryLine: String
    public let isFollowed: Bool
    public let showFollowButton: Bool
    public let isDisabled: Bool
    public let fallbackSystemImage: String
    public let fallbackTint: Color
    public let onTapAvatar: () -> Void
    public let onTapFollow: () -> Void

    public init(
        avatarURL: String,
        primaryLine: String = "",
        secondaryLine: String = "",
        isFollowed: Bool,
        showFollowButton: Bool,
        isDisabled: Bool = false,
        fallbackSystemImage: String = "person.fill",
        fallbackTint: Color = .accentColor,
        onTapAvatar: @escaping () -> Void,
        onTapFollow: @escaping () -> Void
    ) {
        self.avatarURL = avatarURL
        self.primaryLine = primaryLine
        self.secondaryLine = secondaryLine
        self.isFollowed = isFollowed
        self.showFollowButton = showFollowButton
        self.isDisabled = isDisabled
        self.fallbackSystemImage = fallbackSystemImage
        self.fallbackTint = fallbackTint
        self.onTapAvatar = onTapAvatar
        self.onTapFollow = onTapFollow
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            HStack(spacing: 6) {
                Button(action: onTapAvatar) {
                    HStack(spacing: 6) {
                        AvatarView(
                            url: avatarURL,
                            size: 24,
                            fallbackSystemImage: fallbackSystemImage,
                            fallbackTint: fallbackTint
                        )

                        if !primaryLine.isEmpty || !secondaryLine.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                if !primaryLine.isEmpty {
                                    Text(primaryLine)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color(uiColor: .label))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                if !secondaryLine.isEmpty {
                                    Text(secondaryLine)
                                        .font(.system(size: 10.5, weight: .regular))
                                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: 165, minHeight: 24, maxHeight: 24, alignment: .leading)
                            .clipped()
                            .layoutPriority(1)
                        }
                    }
                    .frame(height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tint(.primary)
                .accessibilityLabel("回到顶部")

                if showFollowButton {
                    Button(action: onTapFollow) {
                        Text(isFollowed ? "已关注" : "关注")
                            .font(.system(size: 11.5, weight: .semibold))
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 10)
                            .frame(height: 24)
                            .foregroundStyle(isFollowed ? Color(uiColor: .label) : Color.white)
                            .background(
                                isFollowed ? Color(uiColor: .tertiarySystemFill) : Color.accentColor,
                                in: Capsule()
                            )
                            .overlay {
                                Capsule()
                                    .strokeBorder(
                                        isFollowed
                                            ? Color(uiColor: .separator).opacity(0.45)
                                            : Color.white.opacity(0.28),
                                        lineWidth: 0.8
                                    )
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(isDisabled)
                    .accessibilityLabel(isFollowed ? "取消关注" : "关注")
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
    }
}

/// Coordinates high-frequency vertical scroll offsets for tabbed detail pages with a collapsible header.
/// Isolates `scrollOffset` inside an `@Observable` object so parent views and feed lists never re-evaluate while dragging.
@MainActor
public final class EntityHeaderScrollCoordinator<TabKey: Hashable>: ObservableObject {
    public static var defaultPinnedTopClearance: CGFloat { 0 }

    /// Active tab's vertical scroll offset. Read ONLY inside `PinnedEntityHeaderOverlay` transforms.
    @Published public var scrollOffset: CGFloat = 0

    /// Measured unscaled height of the header card.
    @Published public var headerHeight: CGFloat

    /// Measured height of the horizontal category strip.
    @Published public var stripHeight: CGFloat

    /// Discrete collapsed flag with hysteresis for top-bar `CollapsedNavEntityToolbar`.
    @Published public private(set) var isNavCollapsed: Bool = false

    /// Tabs that have been entered and should keep their `ScrollView` mounted to preserve scroll position.
    @Published public var visitedTabs: Set<TabKey> = []

    private var offsetsByTab: [TabKey: CGFloat] = [:]

    private var activeTab: TabKey?

    public init(
        initialHeaderHeight: CGFloat = 100,
        initialStripHeight: CGFloat = 52
    ) {
        self.headerHeight = initialHeaderHeight
        self.stripHeight = initialStripHeight
    }

    public func activateInitialTab(_ tab: TabKey) {
        visitedTabs.insert(tab)
        if activeTab == nil {
            activeTab = tab
        }
    }

    public func isTabMounted(_ tab: TabKey, index: Int, activeIndex: Int) -> Bool {
        visitedTabs.contains(tab) || abs(index - activeIndex) <= 1
    }

    public func evictTab(_ tab: TabKey) {
        visitedTabs.remove(tab)
    }

    public func topSpacerHeight(hasHeader: Bool = true, hasStrip: Bool = true) -> CGFloat {
        let clearance = hasHeader ? 0 : Self.defaultPinnedTopClearance
        let stripSpace = hasStrip ? max(stripHeight, 52) : 10
        return (hasHeader ? headerHeight : 0) + clearance + stripSpace
    }

    public func updateHeaderHeight(_ height: CGFloat, hasHeader: Bool) {
        guard hasHeader else {
            if headerHeight != 0 {
                var tx = Transaction(animation: nil)
                tx.disablesAnimations = true
                withTransaction(tx) {
                    headerHeight = 0
                    updateNavCollapsed(for: scrollOffset, animated: false)
                }
            }
            return
        }
        guard height > 1, abs(height - headerHeight) > 0.5 else { return }
        var tx = Transaction(animation: nil)
        tx.disablesAnimations = true
        withTransaction(tx) {
            headerHeight = height
            updateNavCollapsed(for: scrollOffset, animated: false)
        }
    }

    public func updateStripHeight(_ height: CGFloat) {
        let clamped = max(0, height)
        guard abs(clamped - stripHeight) > 0.5 else { return }
        var tx = Transaction(animation: nil)
        tx.disablesAnimations = true
        withTransaction(tx) {
            stripHeight = clamped
        }
    }

    public func recordScrollOffset(_ newOffset: CGFloat, for tab: TabKey) {
        offsetsByTab[tab] = newOffset
        guard tab == activeTab else { return }
        let collapseLimit = max(headerHeight + 24, 160)
        if newOffset <= collapseLimit || scrollOffset <= collapseLimit {
            if abs(newOffset - scrollOffset) > 0.5 || (newOffset <= 0 && scrollOffset > 0) {
                scrollOffset = newOffset
            }
        }
        updateNavCollapsed(for: newOffset, animated: true)
    }

    public func switchToTab(_ tab: TabKey) {
        visitedTabs.insert(tab)
        guard activeTab != tab else { return }
        activeTab = tab
        let saved = offsetsByTab[tab] ?? 0
        let collapseLimit = max(headerHeight + 24, 160)
        let visualTarget = saved > collapseLimit ? collapseLimit : saved
        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
            scrollOffset = visualTarget
            updateNavCollapsed(for: saved, animated: false)
        }
    }

    private func updateNavCollapsed(for offset: CGFloat, animated: Bool) {
        guard headerHeight > 1 else {
            if isNavCollapsed {
                if animated {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
                        isNavCollapsed = false
                    }
                } else {
                    isNavCollapsed = false
                }
            }
            return
        }
        let distance = max(1, headerHeight - Self.defaultPinnedTopClearance)
        let nextCollapsed: Bool
        if !isNavCollapsed && offset >= distance * 0.56 {
            nextCollapsed = true
        } else if isNavCollapsed && offset <= distance * 0.44 {
            nextCollapsed = false
        } else {
            return
        }
        if animated {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
                isNavCollapsed = nextCollapsed
            }
        } else {
            isNavCollapsed = nextCollapsed
        }
    }
}

private struct EntityHeaderFadeModifier<TabKey: Hashable>: ViewModifier {
    let coordinator: EntityHeaderScrollCoordinator<TabKey>
    let hasHeader: Bool
    let pinnedTopClearance: CGFloat

    func body(content: Content) -> some View {
        let distance = hasHeader ? max(1, coordinator.headerHeight - pinnedTopClearance) : 1
        let progress = min(1, max(0, coordinator.scrollOffset / distance))
        let fadeT = min(1, max(0, progress / 0.58))
        let smoothFade = fadeT * fadeT * (3 - 2 * fadeT)
        let opacity = Double(1 - smoothFade)
        let scale = 1 - 0.03 * progress

        content
            .scaleEffect(scale, anchor: .top)
            .opacity(opacity)
            .allowsHitTesting(progress < 0.50)
    }
}

private struct EntityHeaderCollapseOffsetModifier<TabKey: Hashable>: ViewModifier {
    let coordinator: EntityHeaderScrollCoordinator<TabKey>
    let hasHeader: Bool
    let pinnedTopClearance: CGFloat

    func body(content: Content) -> some View {
        let maxCollapse = hasHeader ? max(0, coordinator.headerHeight - pinnedTopClearance) : 0
        let collapseOffset = coordinator.scrollOffset < 0
            ? coordinator.scrollOffset
            : min(maxCollapse, coordinator.scrollOffset)
        let baseY: CGFloat = hasHeader ? 0 : pinnedTopClearance

        content
            .offset(y: baseY - collapseOffset)
    }
}

public struct PinnedEntityHeaderOverlay<TabKey: Hashable, Header: View, TabStrip: View>: View {
    public let coordinator: EntityHeaderScrollCoordinator<TabKey>
    public let hasHeader: Bool
    public let pinnedTopClearance: CGFloat
    @ViewBuilder public let header: Header
    @ViewBuilder public let tabStrip: TabStrip

    public init(
        coordinator: EntityHeaderScrollCoordinator<TabKey>,
        hasHeader: Bool = true,
        pinnedTopClearance: CGFloat = EntityHeaderScrollCoordinator<TabKey>.defaultPinnedTopClearance,
        @ViewBuilder header: () -> Header,
        @ViewBuilder tabStrip: () -> TabStrip
    ) {
        self.coordinator = coordinator
        self.hasHeader = hasHeader
        self.pinnedTopClearance = pinnedTopClearance
        self.header = header()
        self.tabStrip = tabStrip()
    }

    public var body: some View {
        VStack(spacing: 0) {
            if hasHeader {
                header
                    .background {
                        GeometryReader { geo in
                            Color.clear
                                .onAppear {
                                    coordinator.updateHeaderHeight(geo.size.height, hasHeader: true)
                                }
                                .onChange(of: geo.size.height) { h in
                                    coordinator.updateHeaderHeight(h, hasHeader: true)
                                }
                        }
                    }
                    .modifier(EntityHeaderFadeModifier(
                        coordinator: coordinator,
                        hasHeader: hasHeader,
                        pinnedTopClearance: pinnedTopClearance
                    ))
            } else {
                Color.clear
                    .frame(height: 0)
                    .onAppear {
                        coordinator.updateHeaderHeight(0, hasHeader: false)
                    }
            }

            tabStrip
                .background {
                    GeometryReader { geo in
                        Color.clear
                            .onAppear {
                                coordinator.updateStripHeight(geo.size.height)
                            }
                            .onChange(of: geo.size.height) { h in
                                coordinator.updateStripHeight(h)
                            }
                    }
                }
        }
        .modifier(EntityHeaderCollapseOffsetModifier(
            coordinator: coordinator,
            hasHeader: hasHeader,
            pinnedTopClearance: pinnedTopClearance
        ))
    }
}

public struct HorizontalPagerGeometry: Equatable, Sendable {
    public let containerWidth: CGFloat
    public let contentWidth: CGFloat
    public let offsetX: CGFloat

    public init(containerWidth: CGFloat, contentWidth: CGFloat, offsetX: CGFloat) {
        self.containerWidth = containerWidth
        self.contentWidth = contentWidth
        self.offsetX = offsetX
    }
}

/// Prevents SwiftUI `ScrollView(.horizontal)` `.compatScrollPosition(id:)` from snapping an initially non-first
/// default tab back to index 0 on first layout, and aligns the pager immediately without animation.
@MainActor
public final class HorizontalPagerAligner : ObservableObject {
    @Published public var pendingTabID: String?
    private var didAttemptResync = false

    public init() {}

    public func expectInitialTab(_ targetID: String?, firstTabID: String?) {
        if let targetID, let firstTabID, targetID != firstTabID {
            pendingTabID = targetID
            didAttemptResync = false
        } else {
            pendingTabID = nil
            didAttemptResync = false
        }
    }

    public func clear() {
        pendingTabID = nil
        didAttemptResync = false
    }

    public func shouldIgnoreScrolledChange(_ newID: String?) -> Bool {
        if let pending = pendingTabID, newID != pending {
            return true
        }
        pendingTabID = nil
        return false
    }

    public func syncIfNeeded(
        geometry: HorizontalPagerGeometry,
        tabIDs: [String],
        proxy: ScrollViewProxy,
        setScrolledID: @escaping @MainActor (String?) -> Void
    ) {
        guard let targetID = pendingTabID,
              geometry.containerWidth > 0,
              let targetIndex = tabIDs.firstIndex(of: targetID) else { return }
        let expectedX = CGFloat(targetIndex) * geometry.containerWidth
        guard geometry.contentWidth >= expectedX + geometry.containerWidth - 2 else { return }
        if abs(geometry.offsetX - expectedX) <= 2 {
            pendingTabID = nil
            return
        }
        var tx = Transaction(animation: nil)
        tx.disablesAnimations = true
        withTransaction(tx) {
            proxy.scrollTo(targetID, anchor: .leading)
        }
        guard !didAttemptResync else { return }
        didAttemptResync = true
        Task { @MainActor [weak self] in
            var resetTx = Transaction(animation: nil)
            resetTx.disablesAnimations = true
            withTransaction(resetTx) {
                if self?.pendingTabID == targetID {
                    setScrolledID(nil)
                }
            }
            await Task.yield()
            guard let self, self.pendingTabID == targetID else { return }
            var jumpTx = Transaction(animation: nil)
            jumpTx.disablesAnimations = true
            withTransaction(jumpTx) {
                setScrolledID(targetID)
                proxy.scrollTo(targetID, anchor: .leading)
            }
            try? await Task.sleep(for: .milliseconds(350))
            if self.pendingTabID == targetID {
                self.pendingTabID = nil
            }
        }
    }
}

/// Explicitly binds the active vertical UIScrollView to its NavigationStack child UIViewController's
/// `setContentScrollView(_:for: .bottom)` so iOS 26 `.tabBarMinimizeBehavior(.onScrollDown)`
/// always tracks the currently active tab's vertical scroll view.
public struct ActiveContentScrollViewBinder: UIViewControllerRepresentable {
    public let isActive: Bool

    public init(isActive: Bool) {
        self.isActive = isActive
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeUIViewController(context: Context) -> BinderViewController {
        let controller = BinderViewController()
        controller.onLayoutOrAppear = { [weak coordinator = context.coordinator, weak controller] in
            guard let controller else { return }
            coordinator?.sync(from: controller, isActive: isActive)
        }
        return controller
    }

    public func updateUIViewController(_ uiViewController: BinderViewController, context: Context) {
        uiViewController.onLayoutOrAppear = { [weak coordinator = context.coordinator, weak uiViewController] in
            guard let uiViewController else { return }
            coordinator?.sync(from: uiViewController, isActive: isActive)
        }
        context.coordinator.sync(from: uiViewController, isActive: isActive)
    }

    @MainActor
    public final class Coordinator {
        func sync(from vc: UIViewController, isActive: Bool) {
            guard let scrollView = enclosingVerticalScrollView(for: vc.view) else { return }
            scrollView.scrollsToTop = isActive

            if isActive, let navChild = enclosingNavigationChild(for: vc) {
                if navChild.contentScrollView(for: .bottom) !== scrollView {
                    navChild.setContentScrollView(scrollView, for: .bottom)
                }
            }
        }

        private func enclosingVerticalScrollView(for view: UIView?) -> UIScrollView? {
            var current = view?.superview
            while let candidate = current {
                if let sv = candidate as? UIScrollView {
                    return sv
                }
                current = candidate.superview
            }
            return nil
        }

        private func enclosingNavigationChild(for vc: UIViewController) -> UIViewController? {
            var current: UIViewController? = vc
            while let candidate = current {
                if candidate.parent is UINavigationController {
                    return candidate
                }
                current = candidate.parent
            }
            return nil
        }
    }

    public final class BinderViewController: UIViewController {
        var onLayoutOrAppear: (@MainActor () -> Void)?

        public override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        public override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            onLayoutOrAppear?()
        }

        public override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            onLayoutOrAppear?()
        }
    }
}

import CoolapkKit
import Foundation
import SwiftUI

private struct ZoomNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

private struct SuppressMediaTapKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public typealias MediaOpenAction = @MainActor @Sendable ([FeedMedia], Int, String?) -> Void

private struct MediaOpenActionKey: EnvironmentKey {
    static let defaultValue: MediaOpenAction? = nil
}

private struct OledPureBlackKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    var zoomNamespace: Namespace.ID? {
        get { self[ZoomNamespaceKey.self] }
        set { self[ZoomNamespaceKey.self] = newValue }
    }

    var suppressMediaTap: Bool {
        get { self[SuppressMediaTapKey.self] }
        set { self[SuppressMediaTapKey.self] = newValue }
    }

    var mediaOpenAction: MediaOpenAction? {
        get { self[MediaOpenActionKey.self] }
        set { self[MediaOpenActionKey.self] = newValue }
    }

    var oledPureBlack: Bool {
        get { self[OledPureBlackKey.self] }
        set { self[OledPureBlackKey.self] = newValue }
    }
}

public struct C001PageBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.oledPureBlack) private var oledPureBlack

    public func body(content: Content) -> some View {
        let bg: Color = (colorScheme == .dark && oledPureBlack)
            ? .black
            : Color(.systemGroupedBackground)
        content.background(bg.ignoresSafeArea())
    }
}

public struct C001CardStyleModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    public func body(content: Content) -> some View {
        content
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.05),
                        lineWidth: 0.6
                    )
            }
    }
}

public struct C001NestedSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    public func body(content: Content) -> some View {
        content
            .background(
                Color(.tertiarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.04),
                        lineWidth: 0.5
                    )
            }
    }
}

public extension View {
    @ViewBuilder
    func applyZoomSource(id: String?, in namespace: Namespace.ID?, cornerRadius: CGFloat? = nil) -> some View {
        if #available(iOS 18, *), let id, let namespace {
            if let cornerRadius {
                self.matchedTransitionSource(id: id, in: namespace) { configuration in
                    configuration
                        .background(Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            } else {
                self.matchedTransitionSource(id: id, in: namespace)
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func applyZoomCapsuleSource(id: String?, in namespace: Namespace.ID?) -> some View {
        if #available(iOS 18, *), let id, let namespace {
            self
                .padding(3)
                .matchedTransitionSource(id: id, in: namespace)
                .padding(-3)
        } else {
            self
        }
    }

    @ViewBuilder
    func applyZoomTransition(sourceID: String?, in namespace: Namespace.ID?) -> some View {
        if #available(iOS 18, *), let sourceID, let namespace {
            self.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            self
        }
    }

    func c001CardStyle(cornerRadius: CGFloat = 16) -> some View {
        modifier(C001CardStyleModifier(cornerRadius: cornerRadius))
    }

    func c001NestedSurface(cornerRadius: CGFloat = 12) -> some View {
        modifier(C001NestedSurfaceModifier(cornerRadius: cornerRadius))
    }

    func c001PageBackground() -> some View {
        modifier(C001PageBackgroundModifier())
    }

    func c001NativeTopBar() -> some View {
        self
    }
}

public enum RootTab: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case home = "home"
    case partition = "partition"
    case follow = "follow"
    case swipe = "swipe"
    case profile = "profile"
    case search = "search"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .home: return "首页"
        case .partition: return "分区"
        case .follow: return "关注"
        case .swipe: return "刷动态"
        case .profile: return "我的"
        case .search: return "搜索"
        }
    }

    public var systemImage: String {
        switch self {
        case .home: return "house"
        case .partition: return "square.grid.2x2"
        case .follow: return "person.2"
        case .swipe: return "rectangle.stack"
        case .profile: return "person.crop.circle"
        case .search: return "magnifyingglass"
        }
    }
}

public struct RootTabConfiguration: Codable, Equatable, Sendable {
    public static let defaultOrder: [RootTab] = [
        .home,
        .partition,
        .swipe,
        .profile,
        .search,
        .follow
    ]
    public static let defaultHidden: Set<RootTab> = [.follow]
    public static let requiredTabs: Set<RootTab> = [.home, .profile, .search]
    public static let maxVisibleCount: Int = 5

    public var order: [RootTab]
    public var hidden: Set<RootTab>

    public init(
        order: [RootTab] = RootTabConfiguration.defaultOrder,
        hidden: Set<RootTab> = RootTabConfiguration.defaultHidden
    ) {
        var resolved: [RootTab] = []
        for tab in order where Self.defaultOrder.contains(tab) && !resolved.contains(tab) {
            resolved.append(tab)
        }
        for tab in Self.defaultOrder where !resolved.contains(tab) {
            resolved.append(tab)
        }
        self.order = resolved

        // Required tabs (.home, .profile, .search) can never be hidden.
        var cleanHidden = hidden.subtracting(Self.requiredTabs)
        // Enforce maximum 5 visible tabs so iOS never collapses the bottom bar into a broken "More" tab.
        var visibleCount = 0
        for tab in resolved {
            if Self.requiredTabs.contains(tab) {
                visibleCount += 1
            }
        }
        for tab in resolved where !Self.requiredTabs.contains(tab) {
            if !cleanHidden.contains(tab) {
                if visibleCount < Self.maxVisibleCount {
                    visibleCount += 1
                } else {
                    cleanHidden.insert(tab)
                }
            }
        }
        self.hidden = cleanHidden
    }

    public var visibleTabs: [RootTab] {
        Array(order.filter { !hidden.contains($0) }.prefix(Self.maxVisibleCount))
    }
}

public struct ScopedSearchContext: Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable {
        case topic
        case product
        case app
        case dyh
        case board
        case user

        public var scopeLabel: String {
            switch self {
            case .topic: return "话题"
            case .product: return "数码"
            case .app: return "应用"
            case .dyh: return "看看号"
            case .board: return "板块"
            case .user: return "用户"
            }
        }
    }

    public let kind: Kind
    public let title: String
    public let pageType: String
    public let pageParam: String
    public let boardLink: String

    public init(
        kind: Kind,
        title: String,
        pageType: String,
        pageParam: String,
        boardLink: String = ""
    ) {
        self.kind = kind
        self.title = title
        self.pageType = pageType
        self.pageParam = pageParam
        self.boardLink = boardLink
    }

    public static func board(link: String, title: String) -> ScopedSearchContext {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedLink = link.hasPrefix("#/") ? String(link.dropFirst(1)) : link
        let comp = URLComponents(string: normalizedLink)
            ?? normalizedLink.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URLComponents.init(string:))
        let queryItems = comp?.queryItems ?? []

        func queryValue(_ names: [String]) -> String? {
            for name in names {
                if let val = queryItems.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?.value?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !val.isEmpty {
                    return val
                }
            }
            return nil
        }

        if let tagParam = queryValue(["tag"]) {
            return ScopedSearchContext(
                kind: .board,
                title: cleanTitle.isEmpty ? TopicItem.cleanTitle(tagParam) : cleanTitle,
                pageType: "tag",
                pageParam: TopicItem.cleanTitle(tagParam),
                boardLink: link
            )
        }
        if normalizedLink.lowercased().contains("/product/"),
           let pid = queryValue(["id", "productId", "product_id"]) {
            return ScopedSearchContext(
                kind: .board,
                title: cleanTitle.isEmpty ? "数码板块" : cleanTitle,
                pageType: "product_phone",
                pageParam: pid,
                boardLink: link
            )
        }
        let fallbackParam = cleanTitle.isEmpty ? (FeedLink.inferredPageTitle(from: link) ?? "") : cleanTitle
        return ScopedSearchContext(
            kind: .board,
            title: cleanTitle.isEmpty ? fallbackParam : cleanTitle,
            pageType: "tag",
            pageParam: fallbackParam,
            boardLink: link
        )
    }
}

public enum AppRoute: Hashable, Sendable {
    case feed(id: String, initial: FeedItem? = nil, transitionID: String? = nil, scrollToComments: Bool = false)
    case user(uid: String, initialUsername: String? = nil, initialAvatar: String? = nil, transitionID: String? = nil, initialTab: String? = nil)
    case topic(tag: String, transitionID: String? = nil)
    case product(id: String, initialTitle: String? = nil, transitionID: String? = nil)
    case app(id: String, initialTitle: String? = nil, transitionID: String? = nil)
    case collection(id: String, initialTitle: String? = nil, transitionID: String? = nil)
    case album(id: String, initialTitle: String? = nil, transitionID: String? = nil)
    case dyh(id: String, initialTitle: String? = nil, transitionID: String? = nil)
    case event(id: String, initial: EventItem? = nil, transitionID: String? = nil)
    case page(link: String, title: String, transitionID: String? = nil)
    case scopedSearch(context: ScopedSearchContext, transitionID: String? = nil)
    case partitionHub(transitionID: String? = nil)
    case followFeed(transitionID: String? = nil)
    case productCategoryBrowser(initialCategory: String? = nil, transitionID: String? = nil)
    case coolpic(tag: String, transitionID: String? = nil)
    case messages
    case chat(ukey: String, uid: String, username: String, avatar: String, transitionID: String? = nil)
    case history(transitionID: String? = nil)
    case favorites(transitionID: String? = nil)
    case localFollowList(transitionID: String? = nil)
    case myRecentVisits(transitionID: String? = nil)
    case myLikes(transitionID: String? = nil)
    case myReplies(transitionID: String? = nil)
    case accounts(transitionID: String? = nil)
    case settings(transitionID: String? = nil)
    case contentFilterSettings(transitionID: String? = nil)
    case blacklist(isTopic: Bool, transitionID: String? = nil)
    case deviceIdentity(transitionID: String? = nil)
    case protocolParams(transitionID: String? = nil)
    case about(transitionID: String? = nil)
    case web(url: URL, transitionID: String? = nil)

    public var transitionID: String? {
        switch self {
        case let .feed(_, _, id, _),
             let .user(_, _, _, id, _),
             let .topic(_, id),
             let .product(_, _, id),
             let .app(_, _, id),
             let .collection(_, _, id),
             let .album(_, _, id),
             let .dyh(_, _, id),
             let .event(_, _, id),
             let .page(_, _, id),
             let .scopedSearch(_, id),
             let .partitionHub(id),
             let .followFeed(id),
             let .productCategoryBrowser(_, id),
             let .coolpic(_, id),
             let .chat(_, _, _, _, id),
             let .history(id),
             let .favorites(id),
             let .localFollowList(id),
             let .myRecentVisits(id),
             let .myLikes(id),
             let .myReplies(id),
             let .accounts(id),
             let .settings(id),
             let .contentFilterSettings(id),
             let .blacklist(_, id),
             let .deviceIdentity(id),
             let .protocolParams(id),
             let .about(id),
             let .web(_, id):
            return id
        case .messages:
            return nil
        }
    }

    public func withTransitionID(_ id: String?) -> AppRoute {
        switch self {
        case let .feed(fid, initial, _, scrollToComments):
            return .feed(id: fid, initial: initial, transitionID: id, scrollToComments: scrollToComments)
        case let .user(uid, name, avatar, _, tab): return .user(uid: uid, initialUsername: name, initialAvatar: avatar, transitionID: id, initialTab: tab)
        case let .topic(tag, _): return .topic(tag: tag, transitionID: id)
        case let .product(pid, title, _): return .product(id: pid, initialTitle: title, transitionID: id)
        case let .app(aid, title, _): return .app(id: aid, initialTitle: title, transitionID: id)
        case let .collection(cid, title, _): return .collection(id: cid, initialTitle: title, transitionID: id)
        case let .album(aid, title, _): return .album(id: aid, initialTitle: title, transitionID: id)
        case let .dyh(did, title, _): return .dyh(id: did, initialTitle: title, transitionID: id)
        case let .event(eid, initial, _): return .event(id: eid, initial: initial, transitionID: id)
        case let .page(link, title, _): return .page(link: link, title: title, transitionID: id)
        case let .scopedSearch(context, _): return .scopedSearch(context: context, transitionID: id)
        case .partitionHub: return .partitionHub(transitionID: id)
        case .followFeed: return .followFeed(transitionID: id)
        case let .productCategoryBrowser(initialCategory, _): return .productCategoryBrowser(initialCategory: initialCategory, transitionID: id)
        case let .coolpic(tag, _): return .coolpic(tag: tag, transitionID: id)
        case .messages: return .messages
        case let .chat(ukey, uid, username, avatar, _): return .chat(ukey: ukey, uid: uid, username: username, avatar: avatar, transitionID: id)
        case .history: return .history(transitionID: id)
        case .favorites: return .favorites(transitionID: id)
        case .localFollowList: return .localFollowList(transitionID: id)
        case .myRecentVisits: return .myRecentVisits(transitionID: id)
        case .myLikes: return .myLikes(transitionID: id)
        case .myReplies: return .myReplies(transitionID: id)
        case .accounts: return .accounts(transitionID: id)
        case .settings: return .settings(transitionID: id)
        case .contentFilterSettings: return .contentFilterSettings(transitionID: id)
        case let .blacklist(isTopic, _): return .blacklist(isTopic: isTopic, transitionID: id)
        case .deviceIdentity: return .deviceIdentity(transitionID: id)
        case .protocolParams: return .protocolParams(transitionID: id)
        case .about: return .about(transitionID: id)
        case let .web(url, _): return .web(url: url, transitionID: id)
        }
    }

    public static func from(feedLink: FeedLink, preferredTitle: String? = nil, transitionID: String? = nil) -> AppRoute {
        let cleanTitle = preferredTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleArg = (cleanTitle?.isEmpty == false) ? cleanTitle : nil
        switch feedLink {
        case let .topic(tag): return .topic(tag: tag, transitionID: transitionID)
        case let .user(uid): return .user(uid: uid, transitionID: transitionID)
        case let .feed(id): return .feed(id: id, transitionID: transitionID)
        case let .product(id): return .product(id: id, initialTitle: titleArg, transitionID: transitionID)
        case let .app(id): return .app(id: id, initialTitle: titleArg, transitionID: transitionID)
        case let .collection(id): return .collection(id: id, initialTitle: titleArg, transitionID: transitionID)
        case let .album(id): return .album(id: id, initialTitle: titleArg, transitionID: transitionID)
        case let .dyh(id): return .dyh(id: id, initialTitle: titleArg, transitionID: transitionID)
        case let .event(id): return .event(id: id, transitionID: transitionID)
        case let .question(id): return .feed(id: id, transitionID: transitionID)
        case let .vote(id): return .feed(id: id, transitionID: transitionID)
        case let .page(link):
            if link.lowercased().contains("/product/categorylist") {
                let queryTitle: String? = {
                    guard let comp = URLComponents(string: link),
                          let items = comp.queryItems else { return nil }
                    for key in ["title", "category", "name", "tab", "id", "categoryId"] {
                        if let val = items.first(where: { $0.name.caseInsensitiveCompare(key) == .orderedSame })?.value?
                            .trimmingCharacters(in: .whitespacesAndNewlines),
                           !val.isEmpty {
                            return val
                        }
                    }
                    return nil
                }()
                let initialCat = titleArg ?? queryTitle
                return .productCategoryBrowser(initialCategory: initialCat, transitionID: transitionID)
            }
            let resolvedTitle = titleArg
                ?? FeedLink.inferredPageTitle(from: link)
                ?? "列表"
            return .page(link: link, title: resolvedTitle, transitionID: transitionID)
        case let .web(url): return .web(url: url, transitionID: transitionID)
        }
    }
}

public struct VideoPlayerPresentation: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public let url: URL
    public let title: String
    public let sourceID: String?

    public init(url: URL, title: String = "", sourceID: String? = nil) {
        self.url = url
        self.title = title
        self.sourceID = sourceID
    }
}

public struct ChatMediaContext: Hashable, Sendable {
    public let messageID: String?
    public let rawRequestURL: String
    public let localImageData: Data?

    public init(messageID: String? = nil, rawRequestURL: String, localImageData: Data? = nil) {
        self.messageID = messageID
        self.rawRequestURL = rawRequestURL
        self.localImageData = localImageData
    }
}

public struct MediaViewerPresentation: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public let items: [FeedMedia]
    public let initialIndex: Int
    public let sourcePrefix: String?
    public let chatContextsByIndex: [Int: ChatMediaContext]

    public init(
        items: [FeedMedia],
        initialIndex: Int = 0,
        sourcePrefix: String? = nil,
        chatContextsByIndex: [Int: ChatMediaContext] = [:]
    ) {
        self.items = items
        self.initialIndex = max(0, min(initialIndex, max(0, items.count - 1)))
        self.sourcePrefix = sourcePrefix
        self.chatContextsByIndex = chatContextsByIndex
    }

    public func sourceID(at index: Int) -> String? {
        sourcePrefix.map { "\($0)-\(index)" }
    }
}

public enum ComposeMode: Identifiable, Sendable {
    case newFeed
    case forward(FeedItem)
    case replyToFeed(feedID: String, authorName: String)
    case replyToComment(targetID: String, replyToName: String)

    public var id: String {
        switch self {
        case .newFeed: return "newFeed"
        case let .forward(feed): return "forward-\(feed.id)"
        case let .replyToFeed(id, _): return "replyFeed-\(id)"
        case let .replyToComment(id, _): return "replyComment-\(id)"
        }
    }
}

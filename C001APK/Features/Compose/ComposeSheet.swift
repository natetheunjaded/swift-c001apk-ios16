import CoolapkKit
import PhotosUI
import SwiftUI
import UIKit

@MainActor
private func resignComposeKeyboardImmediately() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

public struct ComposeFloatingOverlayHost: View {
    @Binding public var composeMode: ComposeMode?

    public init(composeMode: Binding<ComposeMode?>) {
        self._composeMode = composeMode
    }

    private func dismissWithSlide() {
        resignComposeKeyboardImmediately()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.9)) {
            composeMode = nil
        }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if let mode = composeMode {
                Color.black.opacity(0.001)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        dismissWithSlide()
                    }
                    .ignoresSafeArea(.all)
                    .transition(.opacity)

                ComposeSheet(mode: mode) {
                    dismissWithSlide()
                }
                .contentShape(Rectangle())
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .offset(y: 42).combined(with: .opacity)
                    )
                )
                .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(.spring(response: 0.24, dampingFraction: 0.9), value: composeMode?.id)
    }
}

public struct ComposeSheet: View {
    public let mode: ComposeMode
    public var onDismiss: (() -> Void)?

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var envDismiss
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var viewModel = ComposeViewModel()
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showEmojiPanel = false
    @State private var showMentionUserPopover = false
    @State private var showMentionTopicPopover = false
    @State private var keyboardOverlapHeight: CGFloat = 0
    @State private var isInputFocused = false
    @State private var editorController = RichEmojiTextEditorController()

    public init(mode: ComposeMode, onDismiss: (() -> Void)? = nil) {
        self.mode = mode
        self.onDismiss = onDismiss
    }

    private func closeSheet() {
        showEmojiPanel = false
        showMentionUserPopover = false
        showMentionTopicPopover = false
        isInputFocused = false
        editorController.resignFocus()
        resignComposeKeyboardImmediately()
        if let onDismiss {
            onDismiss()
        } else {
            envDismiss()
        }
    }

    private var titleText: String {
        switch mode {
        case .newFeed: return "发布动态"
        case .forward: return "转发动态"
        case let .replyToFeed(_, author): return "评论 @\(author)"
        case let .replyToComment(_, name): return "回复 @\(name)"
        }
    }

    private var placeholderText: String {
        switch mode {
        case .newFeed: return "分享数码新鲜事、玩法或点评…"
        case .forward: return "写下转发感想（可选）…"
        case let .replyToFeed(_, author): return "写下给 @\(author) 的评论…"
        case let .replyToComment(_, name): return "回复 @\(name)…"
        }
    }

    private var isQuickReply: Bool {
        if case .newFeed = mode { return false }
        return true
    }

    private var allowsImages: Bool {
        if case .forward = mode { return false }
        return true
    }

    public var body: some View {
        composeRootContainer
            .onAppear {
                isInputFocused = true
            }
            .onChange(of: isInputFocused) { focused in
                if focused, showEmojiPanel || showMentionUserPopover || showMentionTopicPopover {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.9)) {
                        showEmojiPanel = false
                        showMentionUserPopover = false
                        showMentionTopicPopover = false
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                updateKeyboardOverlap(from: note)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                updateKeyboardOverlap(from: note)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
                updateKeyboardOverlap(from: note, hiding: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                if keyboardOverlapHeight != 0 {
                    keyboardOverlapHeight = 0
                }
            }
            .onChange(of: photoItems) { items in
                handleSelectedPhotoItems(items)
            }
    }

    private var composeRootContainer: some View {
        let baseBottomPadding: CGFloat = currentBottomSafeAreaInset() > 0 ? 8 : 10
        return composeMainGlassCard
            .padding(.bottom, keyboardOverlapHeight + baseBottomPadding)
    }

    private var composeMainGlassCard: some View {
        VStack(spacing: 10) {
            cardHeader
            composeBody
        }
        .padding(14)
        .compatGlassShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, 12)
    }

    private func handleSelectedPhotoItems(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        Task {
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    viewModel.addImageData(data)
                }
            }
            photoItems.removeAll()
        }
    }

    private func activeKeyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) {
                return keyWindow
            }
        }
        return scenes.first?.windows.first
    }

    private func currentBottomSafeAreaInset() -> CGFloat {
        activeKeyWindow()?.safeAreaInsets.bottom ?? 0
    }

    private func updateKeyboardOverlap(from notification: Notification, hiding: Bool = false) {
        let duration = (notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
        let curveRaw = (notification.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int) ?? 7
        let targetOverlap: CGFloat
        if hiding {
            targetOverlap = 0
        } else if let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
                  let window = activeKeyWindow() {
            let localFrame = window.convert(endFrame, from: nil)
            if localFrame.maxY >= window.bounds.maxY - 12 {
                let coveredFromBottom = max(0, window.bounds.maxY - localFrame.minY)
                targetOverlap = max(0, coveredFromBottom - window.safeAreaInsets.bottom)
            } else {
                targetOverlap = 0
            }
        } else {
            targetOverlap = keyboardOverlapHeight
        }
        if duration <= 0.01 {
            keyboardOverlapHeight = targetOverlap
        } else if hiding || curveRaw == 7 {
            let snappyDuration = hiding ? min(0.20, max(0.16, duration)) : min(0.24, max(0.18, duration))
            withAnimation(.spring(response: snappyDuration, dampingFraction: 0.9)) {
                keyboardOverlapHeight = targetOverlap
            }
        } else {
            withAnimation(.easeOut(duration: max(0.16, duration))) {
                keyboardOverlapHeight = targetOverlap
            }
        }
    }

    private var cardHeader: some View {
        HStack {
            Button {
                closeSheet()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
                    .compatGlassCircle(interactive: true)
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .contentShape(Circle())
            .disabled(viewModel.isSubmitting)

            Spacer()

            Text(titleText)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            Spacer()

            if viewModel.isSubmitting {
                ProgressView()
                    .frame(width: 62, height: 38)
            } else {
                Button {
                    Task {
                        if await viewModel.submit(mode: mode, appState: appState) {
                            closeSheet()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up")
                            .font(.caption.weight(.bold))
                        Text("发送")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .contentShape(Capsule())
                    .background(Color.accentColor.opacity(0.18), in: Capsule())
                    .compatGlassCapsule(interactive: true)
                    .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .contentShape(Capsule())
            }
        }
    }

    private var composeBody: some View {
        let hasSubTabRow = !isQuickReply && viewModel.subTabOption != .none
        let textMinHeight: CGFloat = isQuickReply ? 104 : (hasSubTabRow ? 84 : 132)
        let textLineRange: ClosedRange<Int> = isQuickReply ? (4...7) : (hasSubTabRow ? (3...6) : (5...10))

        return VStack(spacing: 12) {
            RichEmojiTextEditor(
                placeholderText,
                text: $viewModel.text,
                isFocused: $isInputFocused,
                controller: editorController,
                textStyle: .body,
                minLines: textLineRange.lowerBound,
                maxLines: textLineRange.upperBound
            )
            .padding(12)
            .frame(minHeight: textMinHeight, alignment: .topLeading)
            .background(
                Color(.secondarySystemGroupedBackground).opacity(0.68),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture {
                editorController.focus()
            }

            if !viewModel.pickedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.pickedImages) { item in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: item.image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 68, height: 68)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Button {
                                    viewModel.removeImage(id: item.id)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.white, .black.opacity(0.65))
                                }
                                .padding(3)
                            }
                        }
                    }
                }
            }

            if hasSubTabRow {
                productSubTabInputRow
                    .frame(height: 36)
            }

            toolbarStrip
        }
    }

    @ViewBuilder
    private var productSubTabInputRow: some View {
        switch viewModel.subTabOption {
        case .none:
            EmptyView()
        case .daoshoujia:
            HStack(spacing: 8) {
                TextField("到手价（如 9599）", text: $viewModel.finalPriceInput)
                    .font(.subheadline)
                    .keyboardType(.decimalPad)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(Color(.secondarySystemGroupedBackground).opacity(0.68), in: Capsule())
                TextField("版本配置（如 16GB+512GB）", text: $viewModel.configNameInput)
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(Color(.secondarySystemGroupedBackground).opacity(0.68), in: Capsule())
            }
        case .battery:
            TextField("亮屏续航时长（小时，如 8.5）", text: $viewModel.batteryHoursInput)
                .font(.subheadline)
                .keyboardType(.decimalPad)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color(.secondarySystemGroupedBackground).opacity(0.68), in: Capsule())
        case .benchmark:
            TextField("安兔兔跑分成绩（如 2850000）", text: $viewModel.antutuScoreInput)
                .font(.subheadline)
                .keyboardType(.numberPad)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color(.secondarySystemGroupedBackground).opacity(0.68), in: Capsule())
        case .feedback:
            HStack(spacing: 6) {
                Text("严重程度：")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                ForEach([("1", "较低"), ("2", "一般"), ("3", "次要"), ("4", "严重"), ("5", "致命")], id: \.0) { code, label in
                    let isSel = viewModel.feedbackLevel == code
                    Button {
                        viewModel.feedbackLevel = code
                    } label: {
                        Text(label)
                            .font(.caption.weight(isSel ? .semibold : .regular))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(isSel ? Color.accentColor.opacity(0.18) : Color(.tertiarySystemFill), in: Capsule())
                            .foregroundStyle(isSel ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .frame(height: 36)
        }
    }

    private var toolbarStrip: some View {
        CompatGlassContainer(spacing: 10) {
            HStack(spacing: 10) {
                if allowsImages {
                    PhotosPicker(selection: $photoItems, maxSelectionCount: 9, matching: .images) {
                        Image(systemName: "photo")
                            .font(.body.weight(.semibold))
                            .frame(width: 42, height: 42)
                            .contentShape(Circle())
                            .compatGlassCircle(interactive: true)
                            .foregroundStyle(.primary)
                    }
                    .contentShape(Circle())
                }

                Button {
                    showMentionUserPopover = false
                    showMentionTopicPopover = false
                    showEmojiPanel.toggle()
                } label: {
                    Image(systemName: "face.smiling")
                        .font(.body.weight(.semibold))
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                        .compatGlassCircle(interactive: true)
                        .foregroundStyle(showEmojiPanel ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
                .contentShape(Circle())
                .accessibilityLabel("选择表情")
                .popover(isPresented: $showEmojiPanel, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
                    EmojiPickerView(width: 316, height: 276) { name in
                        editorController.insert(name)
                    }
                    .compatPresentationCompactAdaptationPopover()
                }

                Button {
                    showEmojiPanel = false
                    showMentionTopicPopover = false
                    showMentionUserPopover.toggle()
                } label: {
                    Image(systemName: "at")
                        .font(.body.weight(.semibold))
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                        .compatGlassCircle(interactive: true)
                        .foregroundStyle(showMentionUserPopover ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
                .contentShape(Circle())
                .accessibilityLabel("提及用户")
                .popover(isPresented: $showMentionUserPopover, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
                    ComposeMentionPickerPopover(kind: .user) { insertion in
                        editorController.insert(insertion)
                        showMentionUserPopover = false
                    }
                    .compatPresentationCompactAdaptationPopover()
                }

                Button {
                    showEmojiPanel = false
                    showMentionUserPopover = false
                    showMentionTopicPopover.toggle()
                } label: {
                    Image(systemName: "number")
                        .font(.body.weight(.semibold))
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                        .compatGlassCircle(interactive: true)
                        .foregroundStyle(showMentionTopicPopover ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
                .contentShape(Circle())
                .accessibilityLabel("插入话题")
                .popover(isPresented: $showMentionTopicPopover, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
                    ComposeMentionPickerPopover(kind: .topic) { insertion in
                        editorController.insert(insertion)
                        showMentionTopicPopover = false
                    }
                    .compatPresentationCompactAdaptationPopover()
                }

                Spacer()

                if !isQuickReply {
                    Menu {
                        ForEach(ComposeViewModel.ProductSubTabOption.allCases) { opt in
                            Button {
                                withAnimation(.spring(response: 0.2, dampingFraction: 0.85)) {
                                    viewModel.subTabOption = opt
                                }
                            } label: {
                                HStack {
                                    Text(opt.title)
                                    if viewModel.subTabOption == opt {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "tag")
                                .font(.caption2.weight(.semibold))
                            Text(viewModel.subTabOption.title)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .contentShape(Capsule())
                        .compatGlassCapsule(interactive: true)
                        .foregroundStyle(viewModel.subTabOption == .none ? Color.secondary : Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .contentShape(Capsule())

                    Button {
                        withAnimation(.spring(response: 0.18, dampingFraction: 0.85)) {
                            viewModel.isSelfOnly.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: viewModel.isSelfOnly ? "lock.fill" : "globe")
                                .font(.caption2.weight(.semibold))
                            Text(viewModel.isSelfOnly ? "仅自己" : "公开")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .contentShape(Capsule())
                        .compatGlassCapsule(interactive: true)
                        .foregroundStyle(viewModel.isSelfOnly ? Color.orange : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .contentShape(Capsule())
                }
            }
        }
    }
}

private struct ComposeMentionPickerPopover: View {
    enum Kind {
        case user
        case topic
    }

    let kind: Kind
    let onSelect: (String) -> Void

    @State private var keyword = ""
    @State private var users: [UserBrief] = []
    @State private var topics: [TopicItem] = []
    @State private var isSearching = false

    private var searchPrompt: String {
        kind == .user ? "搜索用户名…" : "搜索话题标签…"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField(searchPrompt, text: $keyword)
                    .font(.subheadline)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !keyword.isEmpty {
                    Button {
                        keyword = ""
                        users = []
                        topics = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 6) {
                    if isSearching {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 32)
                    } else if kind == .user {
                        if users.isEmpty {
                            Text(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "输入用户名搜索" : "未找到匹配用户")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 32)
                        } else {
                            ForEach(users) { user in
                                Button {
                                    onSelect(" @\(user.username) ")
                                } label: {
                                    HStack(spacing: 10) {
                                        AvatarView(url: user.avatar, size: 32)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(user.username)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(.primary)
                                            if user.level > 0 {
                                                Text("Lv.\(user.level)")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        if topics.isEmpty {
                            Text(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "输入话题名称搜索" : "未找到相关话题")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 32)
                        } else {
                            ForEach(topics) { topic in
                                Button {
                                    onSelect(" #\(topic.title)# ")
                                } label: {
                                    HStack(spacing: 8) {
                                        Text("#\(topic.title)#")
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                        Text("\(Formatting.count(topic.feedNum)) 动态")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 10)
                                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 2)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 316, height: 276, alignment: .top)
        .clipped()
        .task(id: keyword) {
            let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                users = []
                topics = []
                isSearching = false
                return
            }
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            isSearching = true
            switch kind {
            case .user:
                users = (try? await API.searchUsers(keyword: trimmed)) ?? []
            case .topic:
                topics = (try? await API.searchTags(keyword: trimmed)) ?? []
            }
            if !Task.isCancelled {
                isSearching = false
            }
        }
    }
}
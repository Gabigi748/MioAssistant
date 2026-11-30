import SwiftUI
import PhotosUI

/// 聊天 tab — full chat interface with 小澪.
struct ChatView: View {
    @StateObject private var viewModel = ChatViewModel()
    @FocusState private var isInputFocused: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Chat header
                    chatHeader

                    Divider()
                        .background(Theme.cardBorder)

                    // Messages area
                    if viewModel.messages.isEmpty && !viewModel.isSending {
                        emptyState
                    } else {
                        messagesList
                    }

                    // Error banner
                    if let error = viewModel.errorMessage {
                        errorBanner(error)
                    }

                    // Pending image preview
                    if viewModel.pendingImageThumbnail != nil {
                        pendingImagePreview
                    }

                    // Input bar
                    inputBar
                }
            }
            .navigationBarHidden(true)
            .onTapGesture {
                isInputFocused = false
            }
            .onChange(of: scenePhase) { newPhase in
                if newPhase == .active {
                    viewModel.startInboxPolling()
                    Task {
                        await viewModel.retryPendingIfNeeded()
                    }
                } else if newPhase == .background {
                    viewModel.stopInboxPolling()
                }
            }
            .onAppear { viewModel.startInboxPolling() }
            .onDisappear { viewModel.stopInboxPolling() }
        }
    }

    // MARK: - Chat Header

    private var chatHeader: some View {
        HStack(spacing: Spacing.md) {
            MioAvatar(size: 40, showGlow: false)

            VStack(alignment: .leading, spacing: 2) {
                Text("小澪")
                    .font(Typography.headline())
                    .foregroundStyle(Theme.textPrimary)

                HStack(spacing: Spacing.xs) {
                    Circle()
                        .fill(Theme.success)
                        .frame(width: 8, height: 8)
                    Text("在線")
                        .font(Typography.caption())
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            Spacer()

            // Clear chat button
            if !viewModel.messages.isEmpty {
                Button {
                    viewModel.clearHistory()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(Spacing.sm)
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .background(.ultraThinMaterial)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: Spacing.lg) {
            Spacer()

            MioAvatar(size: 96)

            Text("嗨～我是小澪！")
                .font(Typography.title2())
                .foregroundStyle(Theme.textPrimary)

            Text("有什麼想聊的嗎？隨時可以傳訊息給我喔 ✿")
                .font(Typography.subheadline())
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xxl)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Messages List

    private var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Spacing.md) {
                    ForEach(viewModel.messages) { message in
                        MessageBubble(
                            message: message,
                            displayContent: viewModel.displayContent(for: message)
                        )
                        .id(message.id)
                    }

                    // Typing indicator
                    if viewModel.isSending && !viewModel.isTypingAnimating {
                        TypingIndicator()
                            .id("typing-indicator")
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
            }
            .onChange(of: viewModel.messages.count) { _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: viewModel.isSending) { _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: viewModel.typingText) { _ in
                scrollToBottom(proxy: proxy)
            }
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        let targetId: String = {
            if viewModel.isSending && !viewModel.isTypingAnimating {
                return "typing-indicator"
            }
            return viewModel.messages.last?.id ?? ""
        }()
        guard !targetId.isEmpty else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo(targetId, anchor: .bottom)
        }
    }

    // MARK: - Error Banner

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
                .font(.system(size: 14))

            Text(message)
                .font(Typography.caption())
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)

            Spacer()

            if viewModel.hasPendingRetry {
                Button {
                    Task {
                        await viewModel.retryPendingIfNeeded()
                    }
                } label: {
                    Text("重試")
                        .font(Typography.caption())
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.accent)
                }
            }

            Button {
                viewModel.dismissError()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(Theme.danger.opacity(0.15))
    }

    // MARK: - Pending Image Preview

    private var pendingImagePreview: some View {
        HStack(spacing: Spacing.sm) {
            if let thumbnail = viewModel.pendingImageThumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: Spacing.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Spacing.sm, style: .continuous)
                            .strokeBorder(Theme.cardBorder, lineWidth: 1)
                    )
            }

            Text("已選擇圖片")
                .font(Typography.caption())
                .foregroundStyle(Theme.textSecondary)

            Spacer()

            Button {
                viewModel.removePendingImage()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Theme.textSecondary)
                    .font(.system(size: 18))
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(.ultraThinMaterial)
    }

    // MARK: - Input Bar

    private var inputBar: some View {
        HStack(spacing: Spacing.md) {
            // Photo picker button
            PhotosPicker(
                selection: $viewModel.selectedPhotoItem,
                matching: .images,
                photoLibrary: .shared()
            ) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(Theme.accent2)
            }
            .onChange(of: viewModel.selectedPhotoItem) { newItem in
                Task {
                    await viewModel.handlePhotoSelection(newItem)
                }
            }

            // Text field
            TextField("傳訊息給小澪…", text: $viewModel.inputText, axis: .vertical)
                .font(Typography.body())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...5)
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: Radius.container, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.container, style: .continuous)
                        .strokeBorder(Theme.cardBorder, lineWidth: 1)
                )
                .focused($isInputFocused)

            // Send button
            Button {
                Task {
                    await viewModel.send()
                }
            } label: {
                ZStack {
                    if viewModel.canSend {
                        Circle()
                            .fill(Gradients.accent)
                    } else {
                        Circle()
                            .fill(Theme.textTertiary)
                    }
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 32, height: 32)
            }
            .disabled(!viewModel.canSend)
            .mioTapFeedback(trigger: viewModel.sendTapCount)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .background(.ultraThinMaterial)
    }
}

// MARK: - Message Bubble

private struct MessageBubble: View {
    let message: ChatMessage
    let displayContent: String

    @State private var showTimestamp: Bool = false

    private var isUser: Bool { message.role == .user }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.sm) {
            if isUser { Spacer(minLength: 60) }

            if !isUser {
                MioAvatar(size: 28, showGlow: false)
                    .alignmentGuide(.bottom) { d in d[.bottom] }
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: Spacing.xs) {
                // Check for image content
                if let imageInfo = extractImagePath(from: displayContent) {
                    VStack(alignment: isUser ? .trailing : .leading, spacing: Spacing.xs) {
                        // Image placeholder indicator
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "photo.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                            Text("圖片")
                                .font(Typography.caption())
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Spacing.sm, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )

                        if let textPart = imageInfo.text, !textPart.isEmpty {
                            Text(textPart)
                                .font(Typography.body())
                                .foregroundStyle(Theme.textPrimary)
                        }
                    }
                    .bubbleStyle(isUser: isUser)
                } else {
                    Text(displayContent)
                        .font(Typography.body())
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                        .bubbleStyle(isUser: isUser)
                }

                // Timestamp
                if showTimestamp {
                    Text(message.date.formatted(date: .omitted, time: .shortened))
                        .font(Typography.caption())
                        .foregroundStyle(Theme.textTertiary)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .onTapGesture {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    showTimestamp.toggle()
                }
            }

            if !isUser { Spacer(minLength: 60) }
        }
    }

    /// Extracts image path and remaining text from a message with "[圖片] path" format.
    private func extractImagePath(from content: String) -> (path: String, text: String?)? {
        guard content.hasPrefix("[圖片]") else { return nil }
        let parts = content.dropFirst("[圖片]".count).trimmingCharacters(in: .whitespaces)
        let lines = parts.components(separatedBy: "\n")
        let path = lines.first ?? ""
        let text = lines.dropFirst().joined(separator: "\n")
        return (path: path, text: text.isEmpty ? nil : text)
    }
}

// MARK: - Bubble Style Modifier

private struct BubbleStyleModifier: ViewModifier {
    let isUser: Bool

    func body(content: Content) -> some View {
        if isUser {
            content
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm + 2)
                .background(
                    LinearGradient(
                        colors: [Theme.accent, Theme.accent2],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: BubbleShape(isUser: true)
                )
        } else {
            content
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm + 2)
                .background(.ultraThinMaterial, in: BubbleShape(isUser: false))
                .overlay(
                    BubbleShape(isUser: false)
                        .strokeBorder(Theme.cardBorder, lineWidth: 0.5)
                )
        }
    }
}

private extension View {
    func bubbleStyle(isUser: Bool) -> some View {
        modifier(BubbleStyleModifier(isUser: isUser))
    }
}

// MARK: - Bubble Shape

/// Chat bubble shape with one corner less rounded for the "tail" direction.
/// Uses manual path for iOS 16.1+ compatibility (UnevenRoundedRectangle is iOS 17+).
private struct BubbleShape: InsettableShape {
    let isUser: Bool
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> BubbleShape {
        BubbleShape(isUser: isUser, insetAmount: insetAmount + amount)
    }

    func path(in rect: CGRect) -> Path {
        let r: CGFloat = max(0, Radius.card - insetAmount)
        let tail: CGFloat = max(0, 4 - insetAmount)
        let bounds = rect.insetBy(dx: insetAmount, dy: insetAmount)

        // Corner radii: TL, TR, BR, BL
        let tl: CGFloat
        let tr: CGFloat
        let br: CGFloat
        let bl: CGFloat

        if isUser {
            // User: bottom-right is the "tail" corner
            tl = r; tr = r; br = tail; bl = r
        } else {
            // Assistant: bottom-left is the "tail" corner
            tl = r; tr = r; br = r; bl = tail
        }

        var path = Path()
        let minX = bounds.minX, minY = bounds.minY
        let maxX = bounds.maxX, maxY = bounds.maxY

        path.move(to: CGPoint(x: minX + tl, y: minY))
        path.addLine(to: CGPoint(x: maxX - tr, y: minY))
        path.addArc(tangent1End: CGPoint(x: maxX, y: minY),
                    tangent2End: CGPoint(x: maxX, y: minY + tr),
                    radius: tr)
        path.addLine(to: CGPoint(x: maxX, y: maxY - br))
        path.addArc(tangent1End: CGPoint(x: maxX, y: maxY),
                    tangent2End: CGPoint(x: maxX - br, y: maxY),
                    radius: br)
        path.addLine(to: CGPoint(x: minX + bl, y: maxY))
        path.addArc(tangent1End: CGPoint(x: minX, y: maxY),
                    tangent2End: CGPoint(x: minX, y: maxY - bl),
                    radius: bl)
        path.addLine(to: CGPoint(x: minX, y: minY + tl))
        path.addArc(tangent1End: CGPoint(x: minX, y: minY),
                    tangent2End: CGPoint(x: minX + tl, y: minY),
                    radius: tl)
        path.closeSubpath()
        return path
    }
}

// MARK: - Typing Indicator

private struct TypingIndicator: View {
    @State private var dotScale: [CGFloat] = [1.0, 1.0, 1.0]

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.sm) {
            MioAvatar(size: 28, showGlow: false)

            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Theme.textSecondary)
                        .frame(width: 8, height: 8)
                        .scaleEffect(dotScale[index])
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.md)
            .background(.ultraThinMaterial, in: BubbleShape(isUser: false))
            .overlay(
                BubbleShape(isUser: false)
                    .strokeBorder(Theme.cardBorder, lineWidth: 0.5)
            )
            .onAppear {
                animateDots()
            }

            Spacer()
        }
    }

    private func animateDots() {
        for i in 0..<3 {
            withAnimation(
                .easeInOut(duration: 0.5)
                .repeatForever(autoreverses: true)
                .delay(Double(i) * 0.2)
            ) {
                dotScale[i] = 1.4
            }
        }
    }
}

// MARK: - Preview

#Preview {
    ChatView().preferredColorScheme(.dark)
}

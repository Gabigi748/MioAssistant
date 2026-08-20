import SwiftUI

// MARK: - RecommendView

/// 推薦主頁（Tab 4）。
/// 頂部 category 切換 → 今日推薦影片列表 → 四態狀態機。
struct RecommendView: View {
    @StateObject private var vm = RecommendViewModel()
    @Environment(\.openURL) private var openURL
    @State private var categoryTapCount = 0
    @State private var cardTapCount = 0

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    categorySelector
                        .padding(.horizontal, Spacing.lg)
                        .padding(.top, Spacing.sm)
                        .padding(.bottom, Spacing.md)

                    contentArea
                }
            }
            .navigationTitle("推薦")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        vm.showHistory = true
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.accent2)
                    }
                }
            }
            .task {
                await vm.loadIfNeeded()
            }
            .onChange(of: vm.selectedCategory) { _ in
                Task { await vm.loadIfNeeded() }
            }
            .sheet(isPresented: $vm.showHistory) {
                HistorySheet(vm: vm)
            }
        }
        .mioSelectionFeedback(trigger: categoryTapCount)
        .mioTapFeedback(trigger: cardTapCount)
    }

    // MARK: - Category Selector

    private var categorySelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                ForEach(RecommendationCategory.allCases) { category in
                    categoryChip(category)
                }
            }
            .padding(.horizontal, Spacing.xs)
        }
    }

    private func categoryChip(_ category: RecommendationCategory) -> some View {
        let isSelected = vm.selectedCategory == category

        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                vm.selectedCategory = category
            }
            categoryTapCount += 1
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 14, weight: .semibold))
                Text(category.title)
                    .font(Typography.subheadline())
                    .fontWeight(isSelected ? .bold : .regular)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.sm + 2)
            .foregroundStyle(isSelected ? .white : Theme.textSecondary)
            .background(
                Group {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.accent, Theme.violet],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    } else {
                        Capsule(style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Theme.cardBorder, lineWidth: 1)
                            )
                    }
                }
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Content Area (4-state machine)

    @ViewBuilder
    private var contentArea: some View {
        switch vm.currentState {
        case .idle, .loading:
            Spacer()
            LoadingView(message: "載入推薦中…")
            Spacer()

        case .error(let msg):
            Spacer()
            ErrorStateView(message: msg) {
                Task { await vm.refresh() }
            }
            Spacer()

        case .empty:
            Spacer()
            EmptyStateView(
                systemImage: "sparkles",
                title: "今天還沒有推薦喔",
                message: "每天早上更新，晚點再來看看吧",
                actionTitle: "重新整理"
            ) {
                Task { await vm.refresh() }
            }
            Spacer()

        case .loaded:
            videoList
        }
    }

    // MARK: - Video List

    private var videoList: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.md) {
                // Date header
                if let date = vm.currentDate {
                    HStack {
                        Text(date)
                            .font(Typography.caption())
                            .foregroundStyle(Theme.textTertiary)
                        Spacer()
                        Text("\(vm.currentVideos.count) 則推薦")
                            .font(Typography.caption())
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, Spacing.xs)
                }

                ForEach(vm.currentVideos) { video in
                    VideoCardView(
                        video: video,
                        category: vm.selectedCategory
                    ) {
                        if let url = URL(string: video.url) {
                            openURL(url)
                            cardTapCount += 1
                        }
                    }
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.95).combined(with: .opacity),
                        removal: .scale(scale: 0.9).combined(with: .opacity)
                    ))
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.xxl)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: vm.currentVideos.count)
        }
        .refreshable {
            await vm.refresh()
        }
    }
}

// MARK: - VideoCardView

/// 單支影片推薦卡片：漸層佔位圖 + 標題 + UP主 + 描述。
private struct VideoCardView: View {
    let video: RecommendationVideo
    let category: RecommendationCategory
    let onTap: () -> Void

    @State private var descExpanded = false

    var body: some View {
        Button(action: onTap) {
            GlassCard(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    // Thumbnail placeholder
                    thumbnailPlaceholder
                        .frame(height: 100)
                        .frame(maxWidth: .infinity)
                        .clipShape(TopRoundedRect(radius: Radius.card))

                    // Content
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        // Title
                        Text(video.title)
                            .font(Typography.headline())
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        // UP + source
                        HStack(spacing: Spacing.sm) {
                            if let up = video.up, !up.isEmpty {
                                Label(up, systemImage: "person.fill")
                                    .font(Typography.caption())
                                    .foregroundStyle(Theme.accent2)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 0)

                            // Source badge
                            Text(category.title)
                                .font(Typography.caption())
                                .foregroundStyle(Theme.violet)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Theme.violet.opacity(0.15),
                                    in: Capsule(style: .continuous)
                                )
                        }

                        // Description (collapsible)
                        if let desc = video.desc, !desc.isEmpty {
                            Text(desc)
                                .font(Typography.footnote())
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(descExpanded ? nil : 2)
                                .multilineTextAlignment(.leading)
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        descExpanded.toggle()
                                    }
                                }
                        }

                        // Tag if present
                        if let tag = video.tag, !tag.isEmpty {
                            Text("#\(tag)")
                                .font(Typography.caption())
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .padding(Spacing.md)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// AsyncImage cover with gradient + SF Symbol fallback when there's no
    /// thumbnail URL yet or the image fails to load.
    private var thumbnailPlaceholder: some View {
        ZStack {
            gradientFallback

            if let pic = video.pic, !pic.isEmpty, let url = URL(string: pic) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .empty:
                        ProgressView()
                            .tint(Theme.textSecondary)
                    case .failure:
                        gradientFallback
                    @unknown default:
                        gradientFallback
                    }
                }
            }
        }
    }

    /// Gradient + category glyph, used as placeholder and failure fallback.
    private var gradientFallback: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.bg3, Theme.violet.opacity(0.3)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: category.systemImage)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Theme.textSecondary.opacity(0.5))
        }
    }
}

// MARK: - HistorySheet

/// Bottom sheet showing historical recommendations for the current category.
private struct HistorySheet: View {
    @ObservedObject var vm: RecommendViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()

                Group {
                    if vm.isLoadingHistory {
                        VStack {
                            Spacer()
                            LoadingView(message: "載入歷史推薦…")
                            Spacer()
                        }
                    } else if vm.historyDays.isEmpty {
                        VStack {
                            Spacer()
                            EmptyStateView(
                                systemImage: "clock",
                                title: "沒有歷史推薦",
                                message: "之後的推薦會記錄在這裡"
                            )
                            Spacer()
                        }
                    } else {
                        historyList
                    }
                }
            }
            .navigationTitle("歷史推薦 — \(vm.selectedCategory.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(Theme.accent2)
                }
            }
            .task {
                await vm.loadHistory()
            }
        }
    }

    private var historyList: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.lg) {
                ForEach(vm.historyDays.indices, id: \.self) { index in
                    let day = vm.historyDays[index]
                    if let videos = day.videos, !videos.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            // Day header
                            Text(day.date ?? "未知日期")
                                .font(Typography.subheadline())
                                .fontWeight(.semibold)
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, Spacing.xs)

                            ForEach(videos) { video in
                                HistoryVideoRow(video: video, category: vm.selectedCategory) {
                                    if let url = URL(string: video.url) {
                                        openURL(url)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
        }
    }
}

// MARK: - HistoryVideoRow

/// Compact row for history list items.
private struct HistoryVideoRow: View {
    let video: RecommendationVideo
    let category: RecommendationCategory
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            GlassCard(padding: Spacing.md) {
                HStack(spacing: Spacing.md) {
                    // Small thumbnail (cover) with gradient + glyph fallback
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.button, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.bg3, Theme.violet.opacity(0.3)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )

                        if let pic = video.pic, !pic.isEmpty, let url = URL(string: pic) {
                            AsyncImage(url: url) { phase in
                                if let image = phase.image {
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } else if phase.error != nil {
                                    Image(systemName: category.systemImage)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(Theme.textSecondary.opacity(0.7))
                                } else {
                                    Color.clear
                                }
                            }
                        } else {
                            Image(systemName: category.systemImage)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Theme.textSecondary.opacity(0.7))
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.button, style: .continuous))

                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(video.title)
                            .font(Typography.subheadline())
                            .fontWeight(.medium)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)

                        if let up = video.up, !up.isEmpty {
                            Text(up)
                                .font(Typography.caption())
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - iOS 16 Compat: Top-rounded clip shape

/// Clips with rounded top corners only. Compatible with iOS 16.1+.
private struct TopRoundedRect: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + radius, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + radius),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Preview

#Preview {
    RecommendView()
        .preferredColorScheme(.dark)
}

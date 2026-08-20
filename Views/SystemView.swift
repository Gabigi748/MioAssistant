import SwiftUI

// MARK: - SystemView

/// 系統監測頁（Tab 5）。顯示 VPS 主機 CPU/RAM/Disk/Network 資訊。
/// 四態：loading → error → empty → loaded。支援下拉刷新 + 自動 5 秒輪詢。
struct SystemView: View {
    @StateObject private var vm = SystemViewModel()
    @State private var refreshTrigger = 0

    var body: some View {
        NavigationStack {
            ZStack {
                Gradients.background.ignoresSafeArea()
                contentArea
            }
            .navigationTitle("系統")
            .refreshable {
                await vm.refresh()
                refreshTrigger += 1
            }
            .onAppear {
                vm.startPolling()
            }
            .onDisappear {
                vm.stopPolling()
            }
        }
        .mioTapFeedback(trigger: refreshTrigger)
    }

    // MARK: - Content State Machine

    @ViewBuilder
    private var contentArea: some View {
        switch vm.state {
        case .loading:
            VStack {
                Spacer()
                LoadingView(message: "正在連接主機…")
                Spacer()
            }
        case .error(let msg):
            VStack {
                Spacer()
                ErrorStateView(message: msg) {
                    Task { await vm.refresh() }
                }
                Spacer()
            }
        case .empty:
            VStack {
                Spacer()
                EmptyStateView(
                    systemImage: "server.rack",
                    title: "暫無系統資料",
                    message: "伺服器未回傳監測資料，稍後再試",
                    actionTitle: "重新整理"
                ) {
                    Task { await vm.refresh() }
                }
                Spacer()
            }
        case .loaded:
            statsContent
        }
    }

    // MARK: - Stats Content

    private var statsContent: some View {
        ScrollView {
            VStack(spacing: Spacing.lg) {
                // Host header
                hostHeader
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.sm)

                // 2-column grid: CPU, Memory, Disk
                let columns = [
                    GridItem(.flexible(), spacing: Spacing.md),
                    GridItem(.flexible(), spacing: Spacing.md)
                ]
                LazyVGrid(columns: columns, spacing: Spacing.md) {
                    if let cpu = vm.stats?.cpu {
                        cpuCard(cpu)
                    }
                    if let memory = vm.stats?.memory {
                        memoryCard(memory)
                    }
                    if let disk = vm.stats?.disk {
                        diskCard(disk)
                    }
                }
                .padding(.horizontal, Spacing.lg)

                // Network card (full width)
                if let network = vm.stats?.network {
                    networkCard(network)
                        .padding(.horizontal, Spacing.lg)
                }
            }
            .padding(.bottom, Spacing.xxl)
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: vm.stats?.cpu?.percent)
        }
    }

    // MARK: - Host Header

    private var hostHeader: some View {
        GlassCard(padding: Spacing.md) {
            HStack(spacing: Spacing.md) {
                Image(systemName: "server.rack")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.violet)

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("anzufish.org")
                        .font(Typography.headline())
                        .foregroundStyle(Theme.textPrimary)
                    HStack(spacing: Spacing.xs) {
                        Circle()
                            .fill(Theme.success)
                            .frame(width: 8, height: 8)
                        Text("運作正常")
                            .font(Typography.caption())
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Spacer()

                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    // MARK: - CPU Card

    private func cpuCard(_ cpu: SystemStats.CPU) -> some View {
        GlassCard(padding: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Image(systemName: "cpu")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent2)
                    Text("CPU")
                        .font(Typography.subheadline())
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                }

                percentText(cpu.percent)

                UsageBar(percent: cpu.percent)

                if let count = cpu.count {
                    Text("\(count) 核心")
                        .font(Typography.caption())
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    // MARK: - Memory Card

    private func memoryCard(_ memory: SystemStats.Memory) -> some View {
        GlassCard(padding: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Image(systemName: "memorychip")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent2)
                    Text("記憶體")
                        .font(Typography.subheadline())
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                }

                percentText(memory.percent)

                UsageBar(percent: memory.percent)

                if let used = memory.usedGB, let total = memory.totalGB {
                    Text(String(format: "%.1f / %.1f GB", used, total))
                        .font(Typography.caption())
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    // MARK: - Disk Card

    private func diskCard(_ disk: SystemStats.Disk) -> some View {
        GlassCard(padding: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Image(systemName: "internaldrive")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent2)
                    Text("磁碟")
                        .font(Typography.subheadline())
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                }

                percentText(disk.percent)

                UsageBar(percent: disk.percent)

                if let used = disk.usedGB, let total = disk.totalGB {
                    Text(String(format: "%.1f / %.1f GB", used, total))
                        .font(Typography.caption())
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    // MARK: - Network Card

    private func networkCard(_ network: SystemStats.Network) -> some View {
        GlassCard(padding: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Image(systemName: "network")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent2)
                    Text("網路流量")
                        .font(Typography.subheadline())
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                }

                HStack(spacing: Spacing.xl) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.accent)
                            Text("上行")
                                .font(Typography.caption())
                                .foregroundStyle(Theme.textTertiary)
                        }
                        dataText(SystemViewModel.formatDataSize(network.mbSent))
                    }

                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.violet)
                            Text("下行")
                                .font(Typography.caption())
                                .foregroundStyle(Theme.textTertiary)
                        }
                        dataText(SystemViewModel.formatDataSize(network.mbRecv))
                    }
                }
            }
        }
    }
}

// MARK: - Helpers (iOS 16 compat)

extension SystemView {
    /// Large percent text with animated numeric transition on iOS 17+.
    @ViewBuilder
    private func percentText(_ value: Double) -> some View {
        let text = Text(String(format: "%.1f%%", value))
            .font(.rounded(28, weight: .bold))
            .foregroundStyle(Theme.textPrimary)
        if #available(iOS 17.0, *) {
            text.contentTransition(.numericText())
        } else {
            text
        }
    }

    /// Data size text with animated numeric transition on iOS 17+.
    @ViewBuilder
    private func dataText(_ value: String) -> some View {
        let text = Text(value)
            .font(.rounded(18, weight: .semibold))
            .foregroundStyle(Theme.textPrimary)
        if #available(iOS 17.0, *) {
            text.contentTransition(.numericText())
        } else {
            text
        }
    }
}

// MARK: - UsageBar (自繪漸層進度條)

/// A horizontal progress bar that fills with gradient color based on usage level.
/// Color shifts from green → yellow → red as percentage increases.
private struct UsageBar: View {
    let percent: Double

    /// Normalized fraction (0…1).
    private var fraction: Double {
        min(max(percent / 100.0, 0), 1)
    }

    private var fillColor: Color {
        SystemViewModel.usageColor(for: percent)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // Background track
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(0.08))

                // Filled portion
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [fillColor, fillColor.opacity(0.7)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geo.size.width * fraction)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8), value: fraction)
            }
        }
        .frame(height: 8)
    }
}

// MARK: - Preview

#Preview {
    SystemView()
        .preferredColorScheme(.dark)
}

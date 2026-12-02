import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PingMonitor
    @ObservedObject var loginItems: LoginItemController
    var onClose: () -> Void
    @State private var draft = ""
    @State private var formError: String?
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            separator
            if model.targets.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.targets) { target in
                            TargetRow(target: target) {
                                model.remove(id: target.id)
                            }
                        }
                    }
                }
            }
            separator
            composer
        }
        .frame(width: DockMetrics.width, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.bg)
        .preferredColorScheme(.dark)
        .onExitCommand(perform: onClose)
        .onChange(of: model.panelOpenCount) { _ in
            fieldFocused = true
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(summaryTint)
            Text("Dockman")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text(model.aggregate().title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(summaryTint)
            Spacer(minLength: 8)
            thresholdControl
            Button(action: quit) {
                Text("退出")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.dim)
            }
            .buttonStyle(.plain)
            .help("退出 Dockman")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var thresholdControl: some View {
        HStack(spacing: 6) {
            Text("延迟告警")
                .font(.system(size: 11))
                .foregroundStyle(Palette.dim)
            stepButton(systemName: "minus", enabled: model.threshold > 50) {
                model.setThreshold(model.threshold - 50)
            }
            Text("≥ \(Int(model.threshold)) ms")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.text)
                .frame(width: 78)
            stepButton(systemName: "plus", enabled: model.threshold < 1000) {
                model.setThreshold(model.threshold + 50)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Spacer()
            Text("还没有地址")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text("填入 IP 或域名。Dockman 会在后台每秒 ping 一次，只显示当前状态。")
                .font(.system(size: 12))
                .foregroundStyle(Palette.dim)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("IP 或域名", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .focused($fieldFocused)
                    .disableAutocorrection(true)
                    .onSubmit(commit)
                Button(action: commit) {
                    Text("添加")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.black.opacity(0.82))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(canSubmit ? Palette.ok : Palette.ok.opacity(0.35)))
                }
                .buttonStyle(.plain)
                .disabled(!canSubmit)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )

            HStack(alignment: .center, spacing: 12) {
                Text(footerText)
                    .font(.system(size: 11))
                    .foregroundStyle(footerIsWarning ? Palette.bad : Palette.dim)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Toggle(isOn: loginBinding) {
                    Text("开机启动")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.dim)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .fixedSize()
            }
            .onAppear { loginItems.refresh() }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 1)
    }

    private var summaryTint: Color {
        switch model.aggregate() {
        case .ok: return Palette.ok
        case .bad: return Palette.bad
        case .empty, .pending: return Palette.idle
        }
    }

    private var canSubmit: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var footerText: String {
        if let formError { return formError }
        if let message = loginItems.message { return message }
        return "每秒探测一次，不保留历史"
    }

    private var footerIsWarning: Bool {
        formError != nil || loginItems.message != nil
    }

    private var loginBinding: Binding<Bool> {
        Binding(
            get: { loginItems.enabled },
            set: { loginItems.setEnabled($0) }
        )
    }

    private func stepButton(systemName: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.text.opacity(enabled ? 0.85 : 0.25))
                .frame(width: 18, height: 18)
                .background(Circle().fill(Color.white.opacity(0.07)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func commit() {
        let result = model.add(raw: draft)
        switch result {
        case .success:
            draft = ""
            formError = nil
        case let .failure(error):
            formError = error.message
        }
    }

    private func quit() {
        NSApp.terminate(nil)
    }
}

private struct TargetRow: View {
    @ObservedObject var target: PingTarget
    var onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(Palette.tint(target.state))
                .frame(width: 3, height: 52)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(target.host)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(target.state.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.tint(target.state))
                }
                Text(target.lastLine)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.tint(target.state).opacity(0.92))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 248, alignment: .leading)

            HeartbeatView(target: target)
                .frame(maxWidth: .infinity)
                .frame(height: 68)

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(hovering ? 0.85 : 0.28))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(hovering ? 0.08 : 0)))
            }
            .buttonStyle(.plain)
            .help("移除 \(target.host)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(hovering ? Color.white.opacity(0.035) : Color.clear)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.05))
                .frame(height: 1)
        }
        .onHover { hovering = $0 }
    }
}

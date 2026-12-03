import AppKit
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PingMonitor
    @ObservedObject var loginItems: LoginItemController
    @ObservedObject var wifi: WiFiMonitor
    @ObservedObject var publicIP: PublicIPMonitor
    @ObservedObject var load: SystemLoadMonitor
    @ObservedObject var chrome: PanelChrome
    @ObservedObject var reminders: ReminderCenter
    var onClose: () -> Void
    @State private var draft = ""
    @State private var formError: String?
    @State private var copiedPublicIP = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            pageBar
            switch chrome.page {
            case .status:
                statusPage
            case .notes:
                NotesPage(reminders: reminders)
            }
        }
        .frame(width: DockMetrics.width, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: GlassPanelView.radius, style: .continuous))
        .preferredColorScheme(.dark)
        .onExitCommand(perform: onClose)
        .onChange(of: model.panelOpenCount) { _ in
            if chrome.page == .status {
                fieldFocused = true
            }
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
            if chrome.page == .status {
                Text(model.aggregate().title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(summaryTint)
                Spacer(minLength: 8)
                thresholdControl
            } else {
                Spacer(minLength: 8)
            }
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

    private var pageBar: some View {
        HStack(spacing: 6) {
            ForEach(DockPage.allCases) { page in
                Button {
                    chrome.page = page
                } label: {
                    HStack(spacing: 5) {
                        Text(page.title)
                        if page == .notes, !reminders.items.isEmpty {
                            Text("\(reminders.items.count)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(chrome.page == page ? Palette.text : Palette.dim)
                        }
                    }
                    .font(.system(size: 12, weight: chrome.page == page ? .semibold : .medium))
                    .foregroundStyle(chrome.page == page ? Palette.text : Palette.dim)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(chrome.page == page ? Color.white.opacity(0.12) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .help(page.title)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private var statusPage: some View {
        VStack(spacing: 0) {
            wifiRow
            publicIPRow
            loadRow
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
    }

    private var wifiRow: some View {
        HStack(spacing: 10) {
            Image(systemName: wifi.reading.quality == .off ? "wifi.slash" : "wifi")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(wifiTint)
                .frame(width: 16)
            Text(wifi.reading.ssid)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Text(wifi.reading.channel)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.dim)
            Text(wifi.reading.strength)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(wifiTint)
            if !wifi.reading.quality.title.isEmpty {
                Text(wifi.reading.quality.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(wifiTint)
                    .frame(width: 16, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
        .help("当前 Wi-Fi 的名称、信道和信号强度")
    }

    private var publicIPRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "globe")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.idle)
                .frame(width: 16)
            Text("公网 IP")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text(publicIP.address)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
            Button(action: copyPublicIP) {
                Image(systemName: copiedPublicIP ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(copiedPublicIP ? Palette.ok : Palette.dim)
            }
            .buttonStyle(.plain)
            .disabled(!PublicIPMonitor.isIPAddress(publicIP.address))
            .help(copiedPublicIP ? "已复制" : "把公网地址复制到剪贴板")
            if !publicIP.place.isEmpty {
                Text(publicIP.place)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.dim)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help("公网地址属地")
            }
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .help("本机当前出口的公网地址和属地")
    }

    private var loadRow: some View {
        HStack(spacing: 18) {
            loadItem(symbol: "cpu", title: "CPU", value: load.reading.cpu, tint: load.reading.cpuHot ? Palette.bad : Palette.text)
            loadItem(symbol: "memorychip", title: "内存", value: load.reading.memory, tint: load.reading.memoryHot ? Palette.bad : Palette.text)
            loadItem(symbol: "internaldrive", title: "磁盘剩余", value: load.reading.disk, tint: load.reading.diskLow ? Palette.bad : Palette.text)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .help("本机 CPU 占用、内存用量和启动磁盘剩余空间")
    }

    private func loadItem(symbol: String, title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.idle)
                .frame(width: 14)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
    }

    private func copyPublicIP() {
        guard PublicIPMonitor.isIPAddress(publicIP.address) else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(publicIP.address, forType: .string)
        copiedPublicIP = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            copiedPublicIP = false
        }
    }

    private var wifiTint: Color {
        switch wifi.reading.quality {
        case .strong: return Palette.ok
        case .fair: return Color(red: 0.96, green: 0.76, blue: 0.32)
        case .weak: return Palette.bad
        case .unknown, .off: return Palette.idle
        }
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

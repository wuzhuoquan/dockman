import AppKit
import Combine
import Foundation
import SwiftUI

enum DockPage: String, CaseIterable, Identifiable {
    case status
    case notes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .status: return "状态"
        case .notes: return "便签"
        }
    }
}

final class PanelChrome: ObservableObject {
    @Published var page: DockPage = .status
}

struct Reminder: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var fireAt: Date
}

enum ReminderInputError: Error, Equatable {
    case empty
    case past
    case tooMany

    var message: String {
        switch self {
        case .empty: return "先写要提醒的事"
        case .past: return "时间要晚于现在"
        case .tooMany: return "便签太多了"
        }
    }
}

enum ReminderChoice {
    case dismiss
    case snooze(minutes: Int)
}

final class ReminderCenter: ObservableObject {
    static let shortSnoozeMinutes = 5
    static let longSnoozeMinutes = 30

    @Published private(set) var items: [Reminder] = []

    private let key = "dockman.reminders"
    private var timer: Timer?
    private var presenting = false
    private var nextPromptAt = Date.distantPast
    private let limit = 40

    func start() {
        load()
        deliverDue()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.objectWillChange.send()
            self?.deliverDue()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func add(title rawTitle: String, fireAt: Date) -> Result<Void, ReminderInputError> {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return .failure(.empty) }
        guard fireAt.timeIntervalSinceNow > 1 else { return .failure(.past) }
        guard items.count < limit else { return .failure(.tooMany) }
        items.append(Reminder(id: UUID(), title: String(title.prefix(80)), fireAt: fireAt))
        items.sort { $0.fireAt < $1.fireAt }
        save()
        return .success(())
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    func deliverDue() {
        guard !presenting, Date() >= nextPromptAt else { return }
        guard let due = items.first(where: { $0.fireAt <= Date() }) else { return }
        presenting = true
        guard let choice = ReminderPrompt(reminder: due).run() else {
            presenting = false
            nextPromptAt = Date().addingTimeInterval(15)
            return
        }
        switch choice {
        case .dismiss:
            remove(id: due.id)
        case let .snooze(minutes):
            postpone(id: due.id, minutes: minutes)
        }
        presenting = false
        deliverDue()
    }

    private func postpone(id: UUID, minutes: Int) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].fireAt = Date().addingTimeInterval(TimeInterval(minutes * 60))
        items.sort { $0.fireAt < $1.fireAt }
        save()
    }

    static func absoluteText(_ date: Date) -> String {
        clock.string(from: date)
    }

    static func relativeText(_ date: Date, now: Date = Date()) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds <= 0 { return "到点了" }
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "不到 1 分钟" }
        if minutes < 60 { return "\(minutes) 分钟后" }
        let hours = minutes / 60
        if hours < 48 { return "\(hours) 小时后" }
        return "\(hours / 24) 天后"
    }

    static func selfTest() -> String? {
        let item = Reminder(id: UUID(), title: "喝水", fireAt: Date(timeIntervalSince1970: 1_700_000_000))
        guard let data = try? JSONEncoder().encode([item]),
              let decoded = try? JSONDecoder().decode([Reminder].self, from: data),
              decoded.first?.title == "喝水" else {
            return "reminder codec"
        }
        let now = Date(timeIntervalSince1970: 1_000)
        if relativeText(now.addingTimeInterval(30), now: now) != "不到 1 分钟" { return "relative under a minute" }
        if relativeText(now.addingTimeInterval(120), now: now) != "2 分钟后" { return "relative minutes" }
        if relativeText(now.addingTimeInterval(-5), now: now) != "到点了" { return "relative due" }
        return nil
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let stored = try? JSONDecoder().decode([Reminder].self, from: data) else {
            return
        }
        items = stored.sorted { $0.fireAt < $1.fireAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

private final class ReminderPrompt: NSObject {
    private var choice: ReminderChoice
    private let panel: NSPanel

    init(reminder: Reminder) {
        choice = .snooze(minutes: ReminderCenter.shortSnoozeMinutes)
        let size = NSSize(width: 400, height: 228)
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 2)
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let glass = GlassPanelView(frame: NSRect(origin: .zero, size: size))
        let hosting = NSHostingView(rootView: ReminderCard(
            title: reminder.title,
            time: ReminderCenter.absoluteText(reminder.fireAt),
            onSnoozeShort: { [weak self] in self?.finish(.snooze(minutes: ReminderCenter.shortSnoozeMinutes)) },
            onSnoozeLong: { [weak self] in self?.finish(.snooze(minutes: ReminderCenter.longSnoozeMinutes)) },
            onDismiss: { [weak self] in self?.finish(.dismiss) }
        ))
        hosting.appearance = NSAppearance(named: .darkAqua)
        hosting.sizingOptions = .standardBounds
        hosting.frame = glass.bounds
        hosting.autoresizingMask = [.width, .height]
        glass.addSubview(hosting)
        panel.contentView = glass
    }

    func run() -> ReminderChoice? {
        let previous = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        defer { NSApp.setActivationPolicy(previous) }
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        panel.setFrameOrigin(NSPoint(
            x: screen.midX - panel.frame.width / 2,
            y: screen.midY - panel.frame.height / 2
        ))
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        NSApp.activate(ignoringOtherApps: true)
        let started = Date()
        NSApp.runModal(for: panel)
        panel.orderOut(nil)
        if Date().timeIntervalSince(started) < 0.2 {
            return nil
        }
        return choice
    }

    private func finish(_ next: ReminderChoice) {
        choice = next
        NSApp.stopModal()
    }
}

private struct ReminderCard: View {
    var title: String
    var time: String
    var onSnoozeShort: () -> Void
    var onSnoozeLong: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Palette.ok.opacity(0.16))
                        .frame(width: 28, height: 28)
                    Image(systemName: "bell.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.ok)
                }
                Text("到点了")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ok)
                Spacer(minLength: 8)
                Text(time)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.dim)
            }
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            Spacer(minLength: 20)
            HStack(spacing: 8) {
                cardButton("推迟 \(ReminderCenter.shortSnoozeMinutes) 分钟", prominent: true, action: onSnoozeShort)
                    .keyboardShortcut(.defaultAction)
                cardButton("推迟 \(ReminderCenter.longSnoozeMinutes) 分钟", prominent: false, action: onSnoozeLong)
                Spacer(minLength: 8)
                Button(action: onDismiss) {
                    Text("关闭")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.dim)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: GlassPanelView.radius, style: .continuous))
    }

    private func cardButton(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(prominent ? Color.black.opacity(0.82) : Palette.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(prominent ? Palette.ok : Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
    }
}

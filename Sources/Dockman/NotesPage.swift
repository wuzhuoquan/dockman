import SwiftUI

struct NotesPage: View {
    @ObservedObject var reminders: ReminderCenter
    @State private var draft = ""
    @State private var fireAt = Date().addingTimeInterval(10 * 60)
    @State private var formError: String?
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if reminders.items.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(reminders.items) { item in
                            NoteRow(item: item) {
                                reminders.remove(id: item.id)
                            }
                        }
                    }
                }
            }
            composer
        }
        .onAppear { fieldFocused = true }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "note.text")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Palette.idle)
            Text("还没有便签")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text("写下一件事和时间，到点会弹窗提醒")
                .font(.system(size: 12))
                .foregroundStyle(Palette.dim)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("要提醒的事", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.text)
                    .focused($fieldFocused)
                    .onSubmit(commit)
                DatePicker("时间", selection: $fireAt, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .frame(width: 168)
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
            Text(formError ?? "到点弹窗。可以推迟 5 分钟、30 分钟，或关闭这条便签")
                .font(.system(size: 11))
                .foregroundStyle(formError == nil ? Palette.dim : Palette.bad)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private var canSubmit: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func commit() {
        NSApp.keyWindow?.makeFirstResponder(nil)
        switch reminders.add(title: draft, fireAt: fireAt) {
        case .success:
            draft = ""
            formError = nil
            fieldFocused = true
        case let .failure(error):
            formError = error.message
        }
    }
}

private struct NoteRow: View {
    var item: Reminder
    var onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(due ? Palette.bad : Palette.ok)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(ReminderCenter.absoluteText(item.fireAt))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.dim)
            }
            Spacer(minLength: 8)
            Text(ReminderCenter.relativeText(item.fireAt))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(due ? Palette.bad : Palette.idle)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(hovering ? 0.85 : 0.28))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(hovering ? 0.08 : 0)))
            }
            .buttonStyle(.plain)
            .help("删除这条便签")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(hovering ? Color.white.opacity(0.035) : Color.clear)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.05))
                .frame(height: 1)
        }
        .onHover { hovering = $0 }
    }

    private var due: Bool {
        item.fireAt <= Date()
    }
}

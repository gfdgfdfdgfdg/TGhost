import SwiftUI

struct ChatView: View {
    let chat: ChatSummary

    @EnvironmentObject private var model: AppModel
    @State private var draft = ""
    @FocusState private var composerFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ghostBanner
            transcript
            composer
        }
        .background(Palette.obsidian.ignoresSafeArea())
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Image(systemName: model.hideOnline ? "eye.slash" : "eye")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(model.hideOnline ? Palette.emerald : Palette.silver)
            }
        }
        .onAppear { model.open(chat) }
        .onDisappear { model.closeChat() }
    }

    private var ghostBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "eye.slash.fill")
                .font(.system(size: 10))
            Text(model.ghostMode ? "Прочитано не будет отмечено" : "Обычный режим чтения")
                .font(.system(size: 10, weight: .medium))
            Spacer()
        }
        .foregroundStyle(model.ghostMode ? Palette.emerald.opacity(0.9) : Palette.silver)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(Palette.graphite.opacity(0.9))
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(model.messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.count) { _, _ in
                scrollToBottom(proxy)
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    scrollToBottom(proxy)
                }
            }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField("Сообщение", text: $draft, axis: .vertical)
                .focused($composerFocused)
                .lineLimit(1...5)
                .font(.system(size: 15))
                .foregroundStyle(Palette.softWhite)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8)
                )

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.obsidian)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(canSend ? Palette.emerald : Palette.titanium))
            }
            .disabled(!canSend)
            .buttonStyle(PrimaryAction())
            .accessibilityIdentifier("chat.send")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send() {
        model.sendMessage(draft)
        draft = ""
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        guard let last = model.messages.last else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo(last.id, anchor: .bottom)
        }
    }
}

struct MessageBubble: View {
    let message: MessageItem

    var body: some View {
        HStack {
            if message.isOutgoing { Spacer(minLength: 50) }

            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 3) {
                Text(message.text.isEmpty ? "…" : message.text)
                    .font(.system(size: 14))
                    .foregroundStyle(message.isOutgoing ? Palette.obsidian : Palette.softWhite)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 4) {
                    Text(Self.time.string(from: message.date))
                        .font(.system(size: 9))
                    if message.isOutgoing {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                    }
                }
                .foregroundStyle(message.isOutgoing ? Palette.obsidian.opacity(0.6) : Palette.silver)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(message.isOutgoing ? Palette.emerald : Palette.graphite)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(message.isOutgoing ? 0 : 0.07), lineWidth: 0.8)
            )

            if !message.isOutgoing { Spacer(minLength: 50) }
        }
    }

    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

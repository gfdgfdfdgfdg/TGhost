import SwiftUI
import AVFoundation
import AVKit
import UniformTypeIdentifiers

struct VideoMessageView: View {
    let path: String
    var maxHeight: CGFloat = 300
    @State private var player: AVPlayer?
    @State private var playbackFailed = false

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
                    .frame(maxWidth: 280, maxHeight: maxHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if playbackFailed {
                Label("Видео недоступно", systemImage: "video.slash")
            } else {
                ProgressView()
            }
        }
        .onAppear {
            let url = URL(fileURLWithPath: path)
            let item = AVPlayerItem(url: url)
            let newPlayer = AVPlayer(playerItem: item)
            player = newPlayer
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

struct StickerView: View {
    let path: String
    let format: String
    let emoji: String
    var size: CGFloat = 180

    var body: some View {
        Group {
            if format == "stickerFormatWebm" {
                VideoMessageView(path: path, maxHeight: size)
                    .frame(width: size, height: size)
            } else if let image = ImageCache.shared.image(path: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else if !emoji.isEmpty {
                Text(emoji).font(.system(size: size * 0.55))
            } else {
                Image(systemName: "star.square.on.square").font(.system(size: size * 0.35))
            }
        }
        .frame(width: size, height: size)
        // TGS rendering requires Lottie; never replace it with a fake sticker.
        .overlay(alignment: .bottomTrailing) {
            if format == "stickerFormatTgs" {
                Text("TGS")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
        }
    }
}

struct VoiceMessageView: View {
    let path: String
    let duration: Int
    let title: String

    @State private var player: AVPlayer?
    @State private var isPlaying = false
    @State private var failed = false

    var body: some View {
        HStack(spacing: 10) {
            Button(action: toggle) {
                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 34))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Пауза" : "Воспроизвести")

            VStack(alignment: .leading, spacing: 4) {
                Text(title.isEmpty ? "Голосовое / аудио" : title)
                    .font(.caption)
                    .lineLimit(1)
                HStack(spacing: 2) {
                    ForEach(0..<24, id: \.self) { index in
                        Rectangle()
                            .fill(isPlaying ? Palette.emerald : Palette.silver.opacity(0.5))
                            .frame(width: 2, height: CGFloat(4 + (index * 7 % 15)))
                    }
                }
                .frame(height: 22)
                if duration > 0 { Text(formatDuration(duration)).font(.caption2).foregroundStyle(.secondary) }
                if failed { Text("Формат не поддерживается системным плеером").font(.caption2).foregroundStyle(.red) }
            }
            Spacer(minLength: 0)
        }
        .onDisappear { stop() }
    }

    private func toggle() {
        if isPlaying { player?.pause(); isPlaying = false; return }
        if player == nil {
            let item = AVPlayerItem(url: URL(fileURLWithPath: path))
            player = AVPlayer(playerItem: item)
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        failed = player?.currentItem?.status == .failed
        player?.play()
        isPlaying = !failed
    }

    private func stop() {
        player?.pause()
        player = nil
        isPlaying = false
    }

    private func formatDuration(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

struct DocumentMessageView: View {
    let path: String
    let fileName: String
    let mimeType: String

    var body: some View {
        ShareLink(item: URL(fileURLWithPath: path)) {
            Label(fileName.isEmpty ? "Открыть документ" : fileName, systemImage: "doc")
                .font(.caption)
                .lineLimit(1)
        }
        .accessibilityLabel("Поделиться документом")
    }
}

struct SendDocumentButton: View {
    let action: (URL) -> Void
    @State private var presenting = false

    var body: some View {
        Button { presenting = true } label: { Image(systemName: "paperclip") }
            .fileImporter(isPresented: $presenting, allowedContentTypes: [.item]) { result in
                if case .success(let url) = result {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("tghost-\(UUID().uuidString)-\(url.lastPathComponent)")
                    do {
                        if FileManager.default.fileExists(atPath: tmp.path) { try FileManager.default.removeItem(at: tmp) }
                        try FileManager.default.copyItem(at: url, to: tmp)
                        action(tmp)
                    } catch { /* sendDocument reports transport errors; local read failure is shown by caller when possible. */ }
                }
            }
    }
}

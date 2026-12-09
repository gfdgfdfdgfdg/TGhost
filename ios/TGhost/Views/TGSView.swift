import SwiftUI
import Lottie
import zlib

struct TGSView: UIViewRepresentable {
    let path: String

    func makeUIView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView()
        view.contentMode = .scaleAspectFit
        view.loopMode = .loop
        view.backgroundColor = .clear
        view.clipsToBounds = true
        loadAnimation(in: view)
        return view
    }

    func updateUIView(_ view: LottieAnimationView, context: Context) {
        if context.coordinator.path != path {
            context.coordinator.path = path
            view.stop()
            loadAnimation(in: view)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(path: path) }

    final class Coordinator {
        var path: String
        init(path: String) { self.path = path }
    }

    private func loadAnimation(in view: LottieAnimationView) {
        guard let data = GzipDecoder.inflate(contentsOf: path), !data.isEmpty else { return }
        guard let animation = try? LottieAnimation.from(data: data) else { return }
        view.animation = animation
        view.play()
    }
}

enum GzipDecoder {
    static func inflate(contentsOf path: String) -> Data? {
        guard let source = gzopen(path, "rb") else { return nil }
        defer { gzclose(source) }
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)

        while true {
            let count: Int32 = buffer.withUnsafeMutableBytes { raw in
                guard let base = raw.baseAddress else { return -1 }
                return gzread(source, base, UInt32(raw.count))
            }
            if count == 0 { break }
            if count < 0 { return nil }
            output.append(contentsOf: buffer.prefix(Int(count)))
            if output.count > 4 * 1_024 * 1_024 { return nil } // bounded sticker decoding
        }
        return output
    }
}

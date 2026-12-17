import UIKit
import AVFoundation

enum PhantomReplay {
    struct Line {
        let mine: Bool
        let alias: String
        let text: String
    }
    static func lines(_ entries: [PhantomEntry]) -> [Line] {
        var ids = [Int64:Int]()
        return entries.filter { $0.removed == nil && !$0.text.isEmpty }.suffix(12).map { message in
            if !message.mine && ids[message.sender] == nil { ids[message.sender] = ids.count + 1 }
            return Line(mine: message.mine, alias: message.mine ? "Я" : "Собеседник \(ids[message.sender] ?? 1)", text: String(PhantomMask.scrub(message.text).prefix(120)))
        }
    }

    private static func draw(_ lines: [Line], frame: Int, buffer: CVPixelBuffer) throws {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 720, height: 1280, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        ctx.translateBy(x: 0, y: 1280)
        ctx.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }
        let colors = [UIColor(red: 0.06, green: 0.10, blue: 0.24, alpha: 1).cgColor, UIColor(red: 0.17, green: 0.08, blue: 0.29, alpha: 1).cgColor]
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) {
            ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 720, y: 1280), options: [])
        }
        let title: [NSAttributedString.Key:Any] = [.font:UIFont.systemFont(ofSize: 24, weight: .semibold),.foregroundColor:UIColor.white.withAlphaComponent(0.82)]
        let body: [NSAttributedString.Key:Any] = [.font:UIFont.systemFont(ofSize: 31, weight: .regular),.foregroundColor:UIColor.white]
        let index = min(frame / 42, lines.count - 1)
        let phase = min(1, CGFloat(frame - index * 42) / 10)
        let ease = 1 - pow(1 - phase, 3)
        var y: CGFloat = 1100
        for n in (0...index).reversed() {
            let item = lines[n]
            let text = item.text.replacingOccurrences(of: "\n", with: " ") as NSString
            let layout = text.boundingRect(with: CGSize(width: 486, height: 420), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: body, context: nil)
            let h = min(420, ceil(layout.height)) + 96
            let w = max(270, ceil(layout.width) + 56)
            y -= (h + 22) * (n == index ? ease : 1)
            if y + h < 140 { break }
            let rect = CGRect(x: item.mine ? 670 - w : 50, y: y, width: w, height: h)
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: 140, width: 720, height: 990))
            ctx.setAlpha(n == index ? ease : 1)
            (item.mine ? UIColor(red: 0.24, green: 0.35, blue: 0.82, alpha: 1) : UIColor.white.withAlphaComponent(0.13)).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: 38).fill()
            (item.alias as NSString).draw(at: CGPoint(x: rect.minX + 28, y: y + 20), withAttributes: title)
            text.draw(with: CGRect(x: rect.minX + 28, y: y + 58, width: w - 54, height: h - 78), options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine], attributes: body, context: nil)
            ctx.restoreGState()
        }
        ("EyeGram   /   Replay" as NSString).draw(at: CGPoint(x: 54, y: 78), withAttributes: title)
        UIColor.white.withAlphaComponent(0.66).setFill()
        UIBezierPath(roundedRect: CGRect(x: 54, y: 1158, width: 612 * CGFloat(frame + 1) / CGFloat(lines.count * 42), height: 5), cornerRadius: 2.5).fill()
    }

    private static func music(_ url: URL, seconds: Double) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1),
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * 44100)),
              let samples = pcm.floatChannelData?[0] else { throw CocoaError(.fileWriteUnknown) }
        pcm.frameLength = pcm.frameCapacity
        let notes: [Double] = [220,329.63,440,493.88,293.66,369.99,440,329.63]
        for i in 0..<Int(pcm.frameLength) {
            let t = Double(i) / 44100
            let beat = t.truncatingRemainder(dividingBy: 0.7)
            let wave = 2 * Double.pi * notes[Int(t / 0.7) % notes.count] * beat
            let volume = min(1, beat * 42, (0.7 - beat) * 15) * exp(-4 * beat)
            samples[i] = Float((sin(wave) + 0.2 * sin(2 * wave)) * 0.13 * volume)
        }
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: pcm)
    }
    static func export(_ lines: [Line], sound: Bool, done: @escaping (URL?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("eg-replay-" + UUID().uuidString)
            func finish(_ url: URL?) {
                if url == nil { try? FileManager.default.removeItem(at: dir) }
                DispatchQueue.main.async { done(url) }
            }
            do {
                guard !lines.isEmpty else { finish(nil); return }
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.protectionKey:FileProtectionType.complete])
                let url = dir.appendingPathComponent("Replay.mp4")
                let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
                let video = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:720,AVVideoHeightKey:1280])
                let adapter = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String:720, kCVPixelBufferHeightKey as String:1280])
                guard writer.canAdd(video) else { finish(nil); return }
                writer.add(video)
                guard writer.startWriting() else { finish(nil); return }
                writer.startSession(atSourceTime: .zero)
                let total = lines.count * 42
                for index in 0..<total {
                    try autoreleasepool {
                        let until = Date().addingTimeInterval(6)
                        while !video.isReadyForMoreMediaData && writer.status == .writing && Date() < until { Thread.sleep(forTimeInterval: 0.01) }
                        var pixel: CVPixelBuffer?
                        guard video.isReadyForMoreMediaData, let pool = adapter.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixel) == kCVReturnSuccess, let pixel else { throw CocoaError(.fileWriteUnknown) }
                        try draw(lines, frame: index, buffer: pixel)
                        guard adapter.append(pixel, withPresentationTime: CMTime(value: Int64(index), timescale: 30)) else { throw CocoaError(.fileWriteUnknown) }
                    }
                }
                video.markAsFinished()
                writer.finishWriting {
                    guard writer.status == .completed else { finish(nil); return }
                    if !sound { finish(url); return }
                    do {
                        let audio = dir.appendingPathComponent("Chimes.caf")
                        try music(audio, seconds: Double(total)/30)
                        let mix = AVMutableComposition()
                        for (type, file) in [(AVMediaType.video,url),(.audio,audio)] {
                            let asset = AVURLAsset(url: file)
                            guard let src = asset.tracks(withMediaType: type).first, let dst = mix.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid) else { finish(nil); return }
                            try dst.insertTimeRange(CMTimeRange(start: .zero, duration: asset.duration), of: src, at: .zero)
                        }
                        guard let session = AVAssetExportSession(asset: mix, presetName: AVAssetExportPresetHighestQuality) else { finish(nil); return }
                        session.outputURL = dir.appendingPathComponent("Replay-Sound.mp4")
                        session.outputFileType = .mp4
                        session.exportAsynchronously { finish(session.status == .completed ? session.outputURL : nil) }
                    } catch { finish(nil) }
                }
            } catch { finish(nil) }
        }
    }
}

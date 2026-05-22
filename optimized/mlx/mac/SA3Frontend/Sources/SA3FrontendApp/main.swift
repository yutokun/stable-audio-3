import AppKit
import AVFoundation
import AVKit
import SwiftUI
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        activate()
    }

    static func activate() {
        NSApp.setActivationPolicy(.regular)
        NSApp.unhide(nil)
        NSRunningApplication.current.activate(options: [])
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.isMainAppWindow {
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func activate() {
        Self.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            Self.activate()
        }
    }
}

private extension NSApplication {
    func toggleMainWindowFullScreen() {
        let targetWindow = keyWindow ?? mainWindow ?? windows.first(where: \.isMainAppWindow)
        targetWindow?.toggleFullScreen(nil)
    }
}

private extension NSWindow {
    var isMainAppWindow: Bool {
        styleMask.contains(.titled)
            && canBecomeKey
            && !title.isEmpty
    }
}

enum SA3Model: String, CaseIterable, Identifiable {
    case sfxSmall = "sm-sfx"
    case musicSmall = "sm-music"
    case medium = "medium"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .musicSmall: "Small Music"
        case .sfxSmall: "Small SFX"
        case .medium: "Medium"
        }
    }

    var decoder: String {
        switch self {
        case .musicSmall, .sfxSmall: "same-s"
        case .medium: "same-l"
        }
    }

    var maximumSeconds: Double {
        switch self {
        case .musicSmall, .sfxSmall: 120
        case .medium: 380
        }
    }
}

enum DITDType: String, CaseIterable, Identifiable {
    case fp16
    case fp32

    var id: String { rawValue }
}

struct GenerationResult {
    let outputURL: URL?
    let log: String
}

struct GenerationSettings {
    let model: SA3Model
    let prompt: String
    let negativePrompt: String
    let seconds: Double
    let steps: Int
    let seed: Int
    let cfg: Double
    let apg: Double
    let initAudioPath: String
    let initNoiseLevel: Double
    let inpaintRange: String
    let ditDType: DITDType
    let freeModels: Bool
}

struct SettingTip: Identifiable {
    let id: String
    let titleText: String
    let messageText: String

    func presentationCopy() -> SettingTip {
        SettingTip(
            id: "\(id)-\(UUID().uuidString)",
            titleText: titleText,
            messageText: messageText
        )
    }
}

extension SettingTip {
    static let model = SettingTip(
        id: "model",
        titleText: "モデル",
        messageText: "生成に使う DiT モデルです。Small Music は sm-music / same-s で高速な音楽生成、Small SFX は sm-sfx / same-s で効果音、Medium は medium / same-l でより高品質な音楽生成向けです。Decoder はモデルに合わせて自動選択されます。"
    )
    static let ditDType = SettingTip(
        id: "dit-dtype",
        titleText: "DiT dtype",
        messageText: "DiT の計算精度です。通常は fp16 が推奨です。メモリ使用量を抑え、速度も上がります。PyTorch 参照実装との厳密な再現性が必要な場合だけ fp32 を使います。"
    )
    static let prompt = SettingTip(
        id: "prompt",
        titleText: "Prompt",
        messageText: "生成したい音の説明文です。空文字も指定でき、その場合は無条件生成として扱われます。"
    )
    static let negativePrompt = SettingTip(
        id: "negative-prompt",
        titleText: "Negative Prompt",
        messageText: "避けたい要素を指定します。CFG が 1.0 以外のときに有効で、指定した内容から離れる方向に生成を誘導します。"
    )
    static let length = SettingTip(
        id: "length",
        titleText: "Length",
        messageText: "出力する音声の長さです。Small 系は 2:00、Medium は 6:20 まで指定できます。WAV は指定した秒数に正確にトリムされます。"
    )
    static let steps = SettingTip(
        id: "steps",
        titleText: "Steps",
        messageText: "Pingpong サンプラーのステップ数です。1 は最速、8 が品質と速度のバランスがよい推奨値です。増やすほど時間がかかります。"
    )
    static let seed = SettingTip(
        id: "seed",
        titleText: "Seed",
        messageText: "乱数シードです。同じ設定とシードを使うと結果を再現しやすくなります。空欄の場合はフロントエンドがランダムに選び、ファイル名にも保存します。"
    )
    static let cfg = SettingTip(
        id: "cfg",
        titleText: "CFG",
        messageText: "Classifier-Free Guidance の強さです。1.0 はオフ、1.0 より大きい値は Prompt に寄せ、1.0 未満は無条件または Negative Prompt 側に寄せます。"
    )
    static let apg = SettingTip(
        id: "apg",
        titleText: "APG",
        messageText: "Adaptive Projected Guidance の強さです。CFG が 1.0 以外のときに効きます。1.0 は APG を最大適用し、高い CFG での過飽和を抑えます。"
    )
    static let initAudio = SettingTip(
        id: "init-audio",
        titleText: "Init Audio",
        messageText: "Audio-to-audio や Inpainting の元にする WAV ファイルです。44.1 kHz、16-bit PCM の WAV を指定します。長さは Length に合わせてトリムまたはゼロ埋めされます。"
    )
    static let initNoiseLevel = SettingTip(
        id: "init-noise-level",
        titleText: "Noise",
        messageText: "初期ノイズ量です。Audio-to-audio では 0.4 から 0.8 が変奏向け、1.0 は全面再生成、1.0 より大きい値はより強い変化になります。"
    )
    static let inpaintRange = SettingTip(
        id: "inpaint-range",
        titleText: "Inpaint",
        messageText: "再生成する範囲を START,END 秒で指定します。Init Audio が必要です。指定範囲だけを作り直し、それ以外は元音声を保ちます。"
    )
    static let output = SettingTip(
        id: "output",
        titleText: "Output",
        messageText: "生成した WAV は output フォルダに自動保存されます。相対出力は output 配下、WAV は 44.1 kHz の 16-bit PCM ステレオです。"
    )
    static let freeModels = SettingTip(
        id: "free-models",
        titleText: "Free models after use",
        messageText: "各モデルを使い終わった時点で解放してピークメモリを下げます。通常はオンが推奨です。オフにするとモデルをメモリ上に残します。"
    )
}

struct GeneratedAudio: Identifiable, Hashable {
    let url: URL
    let modifiedAt: Date
    let byteCount: Int64

    var id: String { url.path }
    var filename: String { url.lastPathComponent }

    var randomSeed: String? {
        let stem = url.deletingPathExtension().lastPathComponent
        let range = NSRange(stem.startIndex..<stem.endIndex, in: stem)
        guard let match = Self.seedFilenamePattern.firstMatch(in: stem, range: range),
              let seedRange = Range(match.range(at: 1), in: stem) else {
            return nil
        }
        return String(stem[seedRange])
    }

    private static let seedFilenamePattern = try! NSRegularExpression(
        pattern: "(?:^|-)seed(-?[0-9]+)-[0-9]{8}-[0-9]{6}$"
    )
}

struct AudioPlayerView: View {
    let url: URL?
    let loopPlayback: Bool
    let playbackCoordinator: AudioPlaybackCoordinator
    let onPlaybackStarted: () -> Void
    @StateObject private var controller: AudioPlayerController

    init(
        url: URL?,
        loopPlayback: Bool,
        playbackCoordinator: AudioPlaybackCoordinator,
        onPlaybackStarted: @escaping () -> Void = {}
    ) {
        self.url = url
        self.loopPlayback = loopPlayback
        self.playbackCoordinator = playbackCoordinator
        self.onPlaybackStarted = onPlaybackStarted
        _controller = StateObject(
            wrappedValue: AudioPlayerController(
                url: url,
                loopPlayback: loopPlayback,
                playbackCoordinator: playbackCoordinator
            )
        )
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if !controller.isPlaying {
                    onPlaybackStarted()
                }
                controller.togglePlayback()
            } label: {
                Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .disabled(url == nil)
            .help(controller.isPlaying ? "Pause" : "Play")

            Text(controller.elapsedText)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)

            AudioWaveformView(
                url: url,
                currentTime: controller.currentTime,
                duration: controller.duration,
                onSeek: { controller.seek(to: $0) }
            )
            .disabled(controller.duration <= 0)

            Text(controller.durationText)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
        .onChange(of: url) { _, newURL in
            controller.setURL(newURL)
        }
        .onChange(of: loopPlayback) { _, newValue in
            controller.setLoopPlayback(newValue)
        }
    }
}

struct AudioWaveformView: View {
    let url: URL?
    let currentTime: Double
    let duration: Double
    let onSeek: (Double) -> Void

    @State private var peaks: [Double] = []
    @State private var waveformDuration = 0.0

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                drawWaveform(context: context, size: size)
            }
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.7), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        seek(at: value.location.x, width: proxy.size.width)
                    }
            )
        }
        .frame(minHeight: 28, idealHeight: 32, maxHeight: 34)
        .task(id: url) {
            await loadWaveform()
        }
        .help("Click or drag to seek")
    }

    private func drawWaveform(context: GraphicsContext, size: CGSize) {
        let timelineDuration = effectiveDuration
        let progress = timelineDuration > 0 ? min(max(currentTime / timelineDuration, 0), 1) : 0
        let playbackX = size.width * progress
        let values = peaks.isEmpty ? placeholderPeaks : peaks
        let baseline = size.height / 2
        let inset: CGFloat = 3
        let availableHeight = max(size.height - inset * 2, 1)
        let slotWidth = size.width / CGFloat(values.count)
        let gap = values.count > 1 ? min(CGFloat(1), slotWidth * 0.35) : 0
        let barWidth = max(slotWidth - gap, 0)

        for (index, peak) in values.enumerated() {
            let x = CGFloat(index) * slotWidth + gap / 2
            let amplitude = max(CGFloat(peak), 0.04)
            let height = max(availableHeight * amplitude, 2)
            let rect = CGRect(
                x: x,
                y: baseline - height / 2,
                width: barWidth,
                height: height
            )
            let color = x + barWidth <= playbackX
                ? Color.accentColor
                : Color(nsColor: .secondaryLabelColor).opacity(peaks.isEmpty ? 0.22 : 0.55)
            context.fill(
                Path(roundedRect: rect, cornerRadius: min(barWidth / 2, 2)),
                with: .color(color)
            )
        }

        if timelineDuration > 0 {
            let cursor = CGRect(x: playbackX - 1, y: 2, width: 2, height: max(size.height - 4, 1))
            context.fill(
                Path(roundedRect: cursor, cornerRadius: 1),
                with: .color(Color.primary.opacity(0.55))
            )
        }
    }

    private var effectiveDuration: Double {
        if waveformDuration.isFinite, waveformDuration > 0 {
            return waveformDuration
        }
        return duration
    }

    private var placeholderPeaks: [Double] {
        (0..<64).map { index in
            0.18 + 0.14 * abs(sin(Double(index) * 0.55))
        }
    }

    private func seek(at x: CGFloat, width: CGFloat) {
        let timelineDuration = effectiveDuration
        guard timelineDuration > 0, width > 0 else { return }

        let progress = min(max(Double(x / width), 0), 1)
        onSeek(timelineDuration * progress)
    }

    private func loadWaveform() async {
        guard let url else {
            peaks = []
            waveformDuration = 0
            return
        }

        let waveform = await AudioWaveformLoader.load(from: url)
        guard !Task.isCancelled else { return }
        peaks = waveform.peaks
        waveformDuration = waveform.duration
    }
}

struct AudioWaveformData {
    let peaks: [Double]
    let duration: Double
}

enum AudioWaveformLoader {
    static func load(from url: URL, targetSampleCount: Int = 180) async -> AudioWaveformData {
        await Task.detached(priority: .utility) {
            do {
                let file = try AVAudioFile(forReading: url)
                let format = file.processingFormat
                let frameCount = AVAudioFrameCount(min(file.length, AVAudioFramePosition(UInt32.max)))
                let sampleRate = format.sampleRate
                let duration = sampleRate > 0 ? Double(file.length) / sampleRate : 0
                guard frameCount > 0,
                      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
                    return AudioWaveformData(peaks: [], duration: duration)
                }

                try file.read(into: buffer)
                guard let channelData = buffer.floatChannelData else {
                    return AudioWaveformData(peaks: [], duration: duration)
                }

                let frames = Int(buffer.frameLength)
                let channels = Int(format.channelCount)
                guard frames > 0, channels > 0 else {
                    return AudioWaveformData(peaks: [], duration: duration)
                }

                let sampleCount = min(max(targetSampleCount, 1), frames)
                var peaks = Array(repeating: 0.0, count: sampleCount)

                for sampleIndex in 0..<sampleCount {
                    let startFrame = Int((Double(sampleIndex) / Double(sampleCount)) * Double(frames))
                    let endFrame = sampleIndex == sampleCount - 1
                        ? frames
                        : Int((Double(sampleIndex + 1) / Double(sampleCount)) * Double(frames))
                    var sumOfSquares = 0.0
                    var valueCount = 0

                    for frame in startFrame..<endFrame {
                        for channel in 0..<channels {
                            let value = Double(channelData[channel][frame])
                            sumOfSquares += value * value
                            valueCount += 1
                        }
                    }

                    peaks[sampleIndex] = valueCount > 0
                        ? sqrt(sumOfSquares / Double(valueCount))
                        : 0
                }

                let maxPeak = peaks.max() ?? 0
                guard maxPeak > 0 else {
                    return AudioWaveformData(peaks: peaks, duration: duration)
                }
                return AudioWaveformData(
                    peaks: peaks.map { pow($0 / maxPeak, 0.65) },
                    duration: duration
                )
            } catch {
                return AudioWaveformData(peaks: [], duration: 0)
            }
        }.value
    }
}

@MainActor
final class AudioPlaybackCoordinator: ObservableObject {
    private weak var activeController: AudioPlayerController?

    func willStartPlayback(_ controller: AudioPlayerController) {
        if activeController !== controller {
            activeController?.stopPlayback(notifyCoordinator: false)
        }
        activeController = controller
    }

    func didStopPlayback(_ controller: AudioPlayerController) {
        if activeController === controller {
            activeController = nil
        }
    }

    func stopPlayback(for url: URL) {
        guard activeController?.isPlaying(url) == true else { return }

        activeController?.stopPlayback()
    }
}

@MainActor
final class AudioPlayerController: ObservableObject {
    @Published var currentTime = 0.0
    @Published var duration = 0.0
    @Published var isPlaying = false

    private weak var playbackCoordinator: AudioPlaybackCoordinator?
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var durationLoadTask: Task<Void, Never>?
    private var currentURL: URL?
    private var loopPlayback: Bool

    var elapsedText: String {
        Self.formatTime(currentTime)
    }

    var durationText: String {
        Self.formatTime(duration)
    }

    init(url: URL?, loopPlayback: Bool, playbackCoordinator: AudioPlaybackCoordinator) {
        self.playbackCoordinator = playbackCoordinator
        self.loopPlayback = loopPlayback
        setURL(url)
    }

    deinit {
        if let timeObserver {
            player?.removeTimeObserver(timeObserver)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        durationLoadTask?.cancel()
    }

    func setURL(_ url: URL?) {
        guard currentURL != url else { return }

        stopPlayback()
        if let timeObserver {
            player?.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        durationLoadTask?.cancel()
        durationLoadTask = nil

        currentURL = url
        currentTime = 0
        duration = 0

        guard let url else {
            player = nil
            return
        }

        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        self.player = player
        durationLoadTask = Task { [weak self] in
            guard let loadedDuration = try? await item.asset.load(.duration) else { return }

            await MainActor.run {
                guard self?.currentURL == url else { return }
                self?.duration = max(CMTimeGetSeconds(loadedDuration), 0)
            }
        }

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.currentTime = max(CMTimeGetSeconds(time), 0)
                if let itemDuration = self.player?.currentItem?.duration.seconds,
                   itemDuration.isFinite,
                   itemDuration > 0 {
                    self.duration = itemDuration
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.loopPlayback {
                    self.seek(to: 0)
                    self.player?.play()
                    self.isPlaying = true
                    return
                }

                self.stopPlayback()
                self.seek(to: 0)
            }
        }
    }

    func togglePlayback() {
        guard let player else { return }

        if isPlaying {
            stopPlayback()
        } else {
            playbackCoordinator?.willStartPlayback(self)
            player.play()
            isPlaying = true
        }
    }

    func stopPlayback(notifyCoordinator: Bool = true) {
        player?.pause()
        isPlaying = false
        if notifyCoordinator {
            playbackCoordinator?.didStopPlayback(self)
        }
    }

    func setLoopPlayback(_ loopPlayback: Bool) {
        self.loopPlayback = loopPlayback
    }

    func isPlaying(_ url: URL) -> Bool {
        currentURL == url && isPlaying
    }

    func seek(to seconds: Double) {
        guard let player else { return }

        let clampedSeconds = min(max(seconds, 0), max(duration, 0))
        currentTime = clampedSeconds
        player.seek(to: CMTime(seconds: clampedSeconds, preferredTimescale: 600))
    }

    private static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }

        let roundedSeconds = Int(seconds.rounded())
        return String(format: "%02d:%02d", roundedSeconds / 60, roundedSeconds % 60)
    }
}

actor OutputLogBuffer {
    private var text = ""

    func append(_ fragment: String) {
        text += fragment
    }

    func value() -> String {
        text
    }
}

@MainActor
final class GeneratorViewModel: ObservableObject {
    @Published var selectedModel: SA3Model = .musicSmall {
        didSet {
            setSeconds(seconds)
        }
    }
    @Published var prompt = ""
    @Published var negativePrompt = ""
    @Published var seconds = 30.0
    @Published var secondsText = "30"
    @Published var steps = 8
    @Published var seedText = ""
    @Published var cfg = 1.0
    @Published var apg = 1.0
    @Published var initAudioPath = ""
    @Published var initNoiseLevel = 1.0
    @Published var inpaintRange = ""
    @Published var ditDType: DITDType = .fp16
    @Published var freeModels = true
    @Published var isGenerating = false
    @Published var status = "Ready"
    @Published var log = ""
    @Published var lastOutputURL: URL?
    @Published var generatedAudio: [GeneratedAudio] = []
    @Published var newAudioIDs: Set<String> = []
    @Published var generationProgress = 0.0

    private var currentProcess: Process?
    private var progressTask: Task<Void, Never>?
    private let repoRoot = RepoLocator.findRepoRoot()

    var canGenerate: Bool {
        !isGenerating
    }

    var lengthRange: ClosedRange<Double> {
        1...selectedModel.maximumSeconds
    }

    func setSeconds(_ newValue: Double) {
        let clamped = min(max(newValue, lengthRange.lowerBound), lengthRange.upperBound)
        seconds = clamped
        secondsText = Self.renderNumber(clamped)
    }

    func commitSecondsText() {
        let normalized = secondsText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")

        guard let parsed = Double(normalized), parsed.isFinite else {
            secondsText = Self.renderNumber(seconds)
            return
        }

        setSeconds(parsed)
    }

    func generate() {
        guard !isGenerating else { return }

        commitSecondsText()
        isGenerating = true
        generationProgress = 0
        let settings = currentSettings()
        status = "Starting \(settings.model.rawValue) / \(settings.model.decoder)"
        log = ""
        lastOutputURL = nil

        let outputURL = makeOutputURL(settings: settings)
        startEstimatedProgress(model: settings.model, seconds: settings.seconds)

        Task {
            do {
                let result = try await runSA3(
                    settings: settings,
                    outputURL: outputURL
                )
                lastOutputURL = result.outputURL
                log = result.log
                loadGeneratedAudio(selecting: result.outputURL)
                status = result.outputURL.map { "Saved \($0.path)" } ?? "Finished"
            } catch {
                log += "\n\(error.localizedDescription)"
                status = "Failed"
            }
            finishEstimatedProgress()
            isGenerating = false
            currentProcess = nil
        }
    }

    func stop() {
        currentProcess?.terminate()
        status = "Stopping"
    }

    @discardableResult
    func deleteAudio(_ audio: GeneratedAudio) -> Bool {
        guard confirmDeleteAudio(audio) else { return false }

        do {
            try FileManager.default.removeItem(at: audio.url)
            if lastOutputURL == audio.url {
                lastOutputURL = nil
            }
            newAudioIDs.remove(audio.id)
            loadGeneratedAudio()
            status = "Deleted \(audio.filename)"
            return true
        } catch {
            presentError(
                title: "Could not delete file",
                message: "\(audio.filename)\n\(error.localizedDescription)"
            )
            return false
        }
    }

    func exportAudio(_ audio: GeneratedAudio) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.wav]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = audio.filename

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            let sourceURL = audio.url.standardizedFileURL
            let targetURL = destinationURL.standardizedFileURL

            guard sourceURL != targetURL else {
                status = "Exported \(audio.filename)"
                return
            }

            if FileManager.default.fileExists(atPath: targetURL.path) {
                try FileManager.default.removeItem(at: targetURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: targetURL)
            status = "Exported \(audio.filename)"
        } catch {
            presentError(
                title: "Could not export file",
                message: "\(audio.filename)\n\(error.localizedDescription)"
            )
        }
    }

    func copyRandomSeed(_ audio: GeneratedAudio) {
        guard let seed = audio.randomSeed else { return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(seed, forType: .string)
        status = "Copied seed \(seed)"
    }

    func markAudioPlayed(_ audio: GeneratedAudio) {
        newAudioIDs.remove(audio.id)
    }

    static func openOutputFolder() {
        let outputDirectory = RepoLocator.findRepoRoot().appendingPathComponent("output")
        try? FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        NSWorkspace.shared.open(outputDirectory)
    }

    func toggleGeneration() {
        if isGenerating {
            stop()
        } else {
            generate()
        }
    }

    func chooseInitAudio() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.wav]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            initAudioPath = url.path
        }
    }

    func loadGeneratedAudio(selecting selectedURL: URL? = nil) {
        let outputDirectory = repoRoot.appendingPathComponent("output")
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: outputDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        let audio = urls
            .filter { $0.pathExtension.lowercased() == "wav" }
            .map { url in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                return GeneratedAudio(
                    url: url,
                    modifiedAt: values?.contentModificationDate ?? .distantPast,
                    byteCount: Int64(values?.fileSize ?? 0)
                )
            }
            .sorted { lhs, rhs in
                if lhs.modifiedAt == rhs.modifiedAt {
                    return lhs.filename > rhs.filename
                }
                return lhs.modifiedAt > rhs.modifiedAt
            }

        let currentIDs = Set(audio.map(\.id))
        newAudioIDs.formIntersection(currentIDs)

        if let selectedURL {
            let selectedID = selectedURL.path
            if currentIDs.contains(selectedID) {
                newAudioIDs.insert(selectedID)
            }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                generatedAudio = audio
            }
        } else {
            generatedAudio = audio
        }
    }

    private func confirmDeleteAudio(_ audio: GeneratedAudio) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Delete this audio file?"
        alert.informativeText = "\(audio.filename)\nThis cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func presentError(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .critical
        alert.runModal()
    }

    private func currentSettings() -> GenerationSettings {
        let requestedSeed = Int(seedText.trimmingCharacters(in: .whitespacesAndNewlines))

        return GenerationSettings(
            model: selectedModel,
            prompt: prompt,
            negativePrompt: negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            seconds: min(max(seconds, lengthRange.lowerBound), lengthRange.upperBound),
            steps: max(1, steps),
            seed: requestedSeed ?? Int.random(in: 0...Int(Int32.max)),
            cfg: cfg,
            apg: min(max(apg, 0), 1),
            initAudioPath: initAudioPath.trimmingCharacters(in: .whitespacesAndNewlines),
            initNoiseLevel: max(0.01, initNoiseLevel),
            inpaintRange: inpaintRange.trimmingCharacters(in: .whitespacesAndNewlines),
            ditDType: ditDType,
            freeModels: freeModels
        )
    }

    private func promptFilenamePrefix(_ prompt: String) -> String {
        let normalized = prompt
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: "-")

        let invalidCharacters = CharacterSet(charactersIn: "/\\?%*|\"<>:")
            .union(.controlCharacters)
        let sanitized = normalized
            .unicodeScalars
            .map { invalidCharacters.contains($0) ? "-" : String($0) }
            .joined()
            .components(separatedBy: "-")
            .filter { !$0.isEmpty }
            .joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".- "))

        let prefix = sanitized.isEmpty ? "prompt" : sanitized
        return String(prefix.prefix(48))
    }

    private func defaultOutputFilename(settings: GenerationSettings) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "\(promptFilenamePrefix(settings.prompt))-\(settings.model.rawValue)-seed\(settings.seed)-\(formatter.string(from: Date())).wav"
    }

    private func makeOutputURL(settings: GenerationSettings) -> URL {
        return repoRoot
            .appendingPathComponent("output")
            .appendingPathComponent(defaultOutputFilename(settings: settings))
    }

    private func startEstimatedProgress(model: SA3Model, seconds: Double) {
        progressTask?.cancel()

        let expectedDuration = estimatedGenerationDuration(model: model, seconds: seconds)
        let startedAt = Date()

        progressTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let elapsed = Date().timeIntervalSince(startedAt)
                let linearProgress = elapsed / expectedDuration
                let easedProgress = 1 - pow(1 - min(linearProgress, 1), 2)
                self?.generationProgress = min(max(easedProgress, 0.04), 0.94)

                try? await Task.sleep(for: .milliseconds(120))
            }
        }
    }

    private func finishEstimatedProgress() {
        progressTask?.cancel()
        progressTask = nil
        generationProgress = 1
    }

    private func estimatedGenerationDuration(model: SA3Model, seconds: Double) -> TimeInterval {
        switch model {
        case .musicSmall, .sfxSmall:
            max(5, 4 + seconds * 0.22)
        case .medium:
            max(12, 8 + seconds * 0.75)
        }
    }

    private func runSA3(
        settings: GenerationSettings,
        outputURL: URL
    ) async throws -> GenerationResult {
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let executable = repoRoot.appendingPathComponent("sa3")
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw FrontendError.missingSA3(executable.path)
        }

        var arguments = [
            "--prompt", settings.prompt,
            "--dit", settings.model.rawValue,
            "--decoder", settings.model.decoder,
            "--seconds", Self.renderNumber(settings.seconds),
            "--steps", String(settings.steps),
            "--seed", String(settings.seed),
            "--cfg", Self.renderNumber(settings.cfg),
            "--apg", Self.renderNumber(settings.apg),
            "--init-noise-level", Self.renderNumber(settings.initNoiseLevel),
            "--dit-dtype", settings.ditDType.rawValue,
            "--out", outputURL.path
        ]

        if !settings.negativePrompt.isEmpty {
            arguments += ["--negative-prompt", settings.negativePrompt]
        }

        if !settings.initAudioPath.isEmpty {
            arguments += ["--init-audio", settings.initAudioPath]
        }

        if !settings.inpaintRange.isEmpty {
            arguments += ["--inpaint-range", settings.inpaintRange]
        }

        if settings.freeModels {
            arguments += ["--free-models"]
        } else {
            arguments += ["--no-free-models"]
        }

        await MainActor.run {
            self.log = "$ ./sa3 \(Self.renderArguments(arguments))\n\n"
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repoRoot

        let pipe = Pipe()
        let outputLog = OutputLogBuffer()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let fragment = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            Task {
                await outputLog.append(fragment)
            }
            Task { @MainActor in
                self.log += fragment
            }
        }

        process.standardOutput = pipe
        process.standardError = pipe
        currentProcess = process

        try process.run()
        let terminationStatus = await Task.detached {
            process.waitUntilExit()
            return process.terminationStatus
        }.value
        pipe.fileHandleForReading.readabilityHandler = nil

        let finalLog = await outputLog.value()

        guard terminationStatus == 0 else {
            throw FrontendError.processFailed(Int(terminationStatus))
        }

        return GenerationResult(
            outputURL: FileManager.default.fileExists(atPath: outputURL.path) ? outputURL : nil,
            log: "$ ./sa3 \(Self.renderArguments(arguments))\n\n\(finalLog)"
        )
    }

    private static func renderArguments(_ arguments: [String]) -> String {
        arguments.map { argument in
            if argument.rangeOfCharacter(from: .whitespacesAndNewlines) == nil {
                return argument
            }
            return "'" + argument.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }.joined(separator: " ")
    }

    static func renderNumber(_ value: Double) -> String {
        let rounded = (value * 1000).rounded() / 1000
        if rounded.rounded() == rounded {
            return String(Int(rounded))
        }
        return String(rounded)
    }
}

enum FrontendError: LocalizedError {
    case missingSA3(String)
    case processFailed(Int)

    var errorDescription: String? {
        switch self {
        case .missingSA3(let path):
            "Could not find executable ./sa3 at \(path)."
        case .processFailed(let code):
            "Generation exited with status \(code)."
        }
    }
}

enum RepoLocator {
    static func findRepoRoot() -> URL {
        let sourceURL = URL(fileURLWithPath: #filePath)
        let packageRoot = sourceURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let repoRoot = packageRoot
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        if FileManager.default.fileExists(atPath: repoRoot.appendingPathComponent("sa3").path) {
            return repoRoot
        }

        let candidates = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
            Bundle.main.bundleURL,
            Bundle.main.bundleURL.deletingLastPathComponent()
        ]

        for candidate in candidates {
            if let root = walkUp(from: candidate) {
                return root
            }
        }

        return repoRoot
    }

    private static func walkUp(from url: URL) -> URL? {
        var current = url
        for _ in 0..<8 {
            if FileManager.default.fileExists(atPath: current.appendingPathComponent("sa3").path) {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                return nil
            }
            current = parent
        }
        return nil
    }
}

struct GenerationButtonLabel: View {
    let title: String
    let systemImage: String
    let isGenerating: Bool
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            let clampedProgress = min(max(progress, 0), 1)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(baseColor)

                if isGenerating {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(progressColor)
                        .frame(width: proxy.size.width * clampedProgress)
                        .animation(.easeOut(duration: 0.16), value: clampedProgress)
                }

                Label(title, systemImage: systemImage)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
        }
        .frame(maxWidth: .infinity, minHeight: 36, idealHeight: 36, maxHeight: 36)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(.white.opacity(isGenerating ? 0.18 : 0), lineWidth: 1)
        )
    }

    private var baseColor: Color {
        if isGenerating {
            return Color(nsColor: .systemRed).opacity(0.45)
        }
        return Color.accentColor
    }

    private var progressColor: Color {
        Color(nsColor: .systemRed)
    }
}

struct SettingLabel: View {
    let text: String
    let tip: SettingTip
    let font: Font

    init(_ text: String, tip: SettingTip, font: Font = .body) {
        self.text = text
        self.tip = tip
        self.font = font
    }

    var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .font(font)
            TipHelpButton(tip: tip)
        }
    }
}

struct TipHelpButton: View {
    let tip: SettingTip
    @State private var presentedTip: SettingTip?

    @ViewBuilder
    var body: some View {
        helpButton
            .popover(item: $presentedTip, arrowEdge: .trailing) { presentedTip in
                HelpPopoverContent(tip: presentedTip)
                    .frame(width: 320)
        }
    }

    private var helpButton: some View {
        Button {
            presentedTip = tip.presentationCopy()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tip.titleText) の説明")
        .help("\(tip.titleText) の説明")
    }
}

struct HelpPopoverContent: View {
    let tip: SettingTip

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tip.titleText)
                .font(.headline)
            Text(tip.messageText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
    }
}

struct ContentView: View {
    @StateObject private var viewModel = GeneratorViewModel()
    @StateObject private var playbackCoordinator = AudioPlaybackCoordinator()
    @FocusState private var isLengthFieldFocused: Bool
    @Binding var loopPlayback: Bool

    var body: some View {
        HStack(spacing: 0) {
            controls
                .frame(width: 360)
            Divider()
            audioPane
                .frame(minWidth: 320, maxWidth: .infinity)
        }
        .frame(minWidth: 840, minHeight: 560)
        .onAppear {
            AppDelegate.activate()
            viewModel.loadGeneratedAudio()
        }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 8) {
                        SettingLabel("Model", tip: .model, font: .headline)
                        Picker("Model", selection: $viewModel.selectedModel) {
                            ForEach(SA3Model.allCases) { model in
                                Text(model.title).tag(model)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SettingLabel("Length", tip: .length, font: .headline)
                        HStack(spacing: 12) {
                            Slider(
                                value: steppedBinding(lengthSecondsBinding, step: 1, range: viewModel.lengthRange),
                                in: viewModel.lengthRange
                            )
                            TextField("seconds", text: $viewModel.secondsText)
                                .textFieldStyle(.roundedBorder)
                                .monospacedDigit()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                                .focused($isLengthFieldFocused)
                                .onSubmit {
                                    viewModel.commitSecondsText()
                                }
                                .onChange(of: isLengthFieldFocused) { _, isFocused in
                                    if !isFocused {
                                        viewModel.commitSecondsText()
                                    }
                                }
                            Text("sec")
                                .foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SettingLabel("Prompt", tip: .prompt, font: .headline)
                        TextEditor(text: $viewModel.prompt)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(.separator, lineWidth: 1)
                            )
                            .frame(minHeight: 140)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SettingLabel("Negative Prompt", tip: .negativePrompt, font: .headline)
                        TextEditor(text: $viewModel.negativePrompt)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(.separator, lineWidth: 1)
                            )
                            .frame(minHeight: 96)

                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                            GridRow {
                                SettingLabel("DiT dtype", tip: .ditDType)
                                Picker("DiT dtype", selection: $viewModel.ditDType) {
                                    ForEach(DITDType.allCases) { dtype in
                                        Text(dtype.rawValue).tag(dtype)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Sampling")
                            .font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                            GridRow {
                                SettingLabel("Steps", tip: .steps)
                                Stepper(value: $viewModel.steps, in: 1...64) {
                                    Text("\(viewModel.steps)")
                                        .monospacedDigit()
                                        .frame(width: 42, alignment: .leading)
                                }
                            }

                            GridRow {
                                SettingLabel("Seed", tip: .seed)
                                TextField("random", text: $viewModel.seedText)
                                    .textFieldStyle(.roundedBorder)
                            }

                            GridRow {
                                SettingLabel("CFG", tip: .cfg)
                                HStack(spacing: 10) {
                                    Slider(value: steppedBinding($viewModel.cfg, step: 0.1, range: -5...12), in: -5...12)
                                    Text(GeneratorViewModel.renderNumber(viewModel.cfg))
                                        .monospacedDigit()
                                        .frame(width: 44, alignment: .trailing)
                                }
                            }

                            GridRow {
                                SettingLabel("APG", tip: .apg)
                                HStack(spacing: 10) {
                                    Slider(value: steppedBinding($viewModel.apg, step: 0.05, range: 0...1), in: 0...1)
                                    Text(GeneratorViewModel.renderNumber(viewModel.apg))
                                        .monospacedDigit()
                                        .frame(width: 44, alignment: .trailing)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SettingLabel("Init Audio", tip: .initAudio, font: .headline)
                        HStack(spacing: 8) {
                            TextField("WAV path", text: $viewModel.initAudioPath)
                                .textFieldStyle(.roundedBorder)
                            Button {
                                viewModel.chooseInitAudio()
                            } label: {
                                Image(systemName: "folder")
                            }
                            .help("Choose init audio")
                        }

                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                            GridRow {
                                SettingLabel("Noise", tip: .initNoiseLevel)
                                HStack(spacing: 10) {
                                    Slider(value: steppedBinding($viewModel.initNoiseLevel, step: 0.01, range: 0.01...2), in: 0.01...2)
                                    Text(GeneratorViewModel.renderNumber(viewModel.initNoiseLevel))
                                        .monospacedDigit()
                                        .frame(width: 44, alignment: .trailing)
                                }
                            }

                            GridRow {
                                SettingLabel("Inpaint", tip: .inpaintRange)
                                TextField("START,END", text: $viewModel.inpaintRange)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SettingLabel("Output", tip: .output, font: .headline)
                        Toggle(isOn: $viewModel.freeModels) {
                            SettingLabel("Free models after use", tip: .freeModels)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxHeight: .infinity)

            Divider()

            generationButton
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(.bar)
        }
    }

    private var audioPane: some View {
        VStack(alignment: .leading, spacing: 16) {
            audioList
                .frame(maxHeight: .infinity)
        }
    }

    private var generationButton: some View {
        Button {
            viewModel.toggleGeneration()
        } label: {
            GenerationButtonLabel(
                title: viewModel.isGenerating ? "Stop" : "Generate",
                systemImage: viewModel.isGenerating ? "stop.fill" : "waveform",
                isGenerating: viewModel.isGenerating,
                progress: viewModel.generationProgress
            )
        }
        .keyboardShortcut(.return, modifiers: .command)
        .buttonStyle(.plain)
    }

    private var audioList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                if viewModel.generatedAudio.isEmpty {
                    Text("No generated audio yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
                } else {
                    ForEach(Array(viewModel.generatedAudio.enumerated()), id: \.element.id) { index, audio in
                        audioRow(audio, isNew: viewModel.newAudioIDs.contains(audio.id))
                            .transition(
                                .asymmetric(
                                    insertion: .move(edge: .top).combined(with: .opacity),
                                    removal: .opacity
                                )
                            )
                        if index < viewModel.generatedAudio.count - 1 {
                            Rectangle()
                                .fill(Color(nsColor: .separatorColor))
                                .frame(height: 1)
                                .opacity(0.45)
                                .padding(.horizontal, 10)
                        }
                    }
                }
            }
            .padding(8)
            .animation(
                .spring(response: 0.42, dampingFraction: 0.82),
                value: viewModel.generatedAudio.map(\.id)
            )
        }
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func audioRow(_ audio: GeneratedAudio, isNew: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(audio.filename)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(audio.filename)
                        if isNew {
                            Text("NEW")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color(nsColor: .systemGreen))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(nsColor: .systemGreen).opacity(0.14))
                                .clipShape(Capsule())
                                .fixedSize()
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    Text("\(formatDate(audio.modifiedAt)) - \(formatBytes(audio.byteCount))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    if viewModel.deleteAudio(audio) {
                        playbackCoordinator.stopPlayback(for: audio.url)
                    }
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(Color(nsColor: .systemRed))
                }
                .buttonStyle(.borderless)
                .help("Delete file")
            }

            AudioPlayerView(
                url: audio.url,
                loopPlayback: loopPlayback,
                playbackCoordinator: playbackCoordinator,
                onPlaybackStarted: {
                    viewModel.markAudioPlayed(audio)
                }
            )
                .frame(height: 52)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isNew ? Color(nsColor: .systemGreen).opacity(0.10) : Color.clear)
        )
        .contentShape(Rectangle())
        .contextMenu {
            Button {
                viewModel.copyRandomSeed(audio)
            } label: {
                Label("Copy Seed", systemImage: "number")
            }
            .disabled(audio.randomSeed == nil)

            Button {
                viewModel.exportAudio(audio)
            } label: {
                Label("Export...", systemImage: "square.and.arrow.up")
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func formatBytes(_ byteCount: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    }

    private var lengthSecondsBinding: Binding<Double> {
        Binding(
            get: { viewModel.seconds },
            set: { viewModel.setSeconds($0) }
        )
    }

    private func steppedBinding(
        _ value: Binding<Double>,
        step: Double,
        range: ClosedRange<Double>
    ) -> Binding<Double> {
        Binding(
            get: { value.wrappedValue },
            set: { newValue in
                let stepped = (newValue / step).rounded() * step
                value.wrappedValue = min(max(stepped, range.lowerBound), range.upperBound)
            }
        )
    }

}

@main
struct SA3FrontendApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var loopPlayback = false

    var body: some Scene {
        WindowGroup("Stable Audio 3 MLX") {
            ContentView(loopPlayback: $loopPlayback)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Open Output Folder") {
                    GeneratorViewModel.openOutputFolder()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }

            CommandGroup(after: .windowArrangement) {
                Button("Toggle Full Screen") {
                    NSApp.toggleMainWindowFullScreen()
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button("Toggle Full Screen") {
                    NSApp.toggleMainWindowFullScreen()
                }
                .keyboardShortcut("f", modifiers: [.command, .control])
            }

            CommandMenu("Playback") {
                Toggle("Loop Playback", isOn: $loopPlayback)
                    .keyboardShortcut("l", modifiers: [.command])
            }
        }
    }
}

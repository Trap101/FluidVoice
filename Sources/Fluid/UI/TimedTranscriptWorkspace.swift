import AVFoundation
import Combine
import SwiftUI

@MainActor
final class TranscriptPlayer: ObservableObject {
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var isPlaying = false
    @Published var rate: Float = 1

    private var player: AVPlayer?
    private var timeObserver: Any?

    func load(path: String?, duration: TimeInterval) {
        self.stop()
        guard let path, FileManager.default.fileExists(atPath: path) else { return }
        let player = AVPlayer(url: URL(fileURLWithPath: path))
        self.player = player
        self.duration = duration
        self.timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.currentTime = max(0, time.seconds)
                if self.duration > 0, self.currentTime >= self.duration - 0.1 {
                    self.isPlaying = false
                }
            }
        }
    }

    func togglePlayback() {
        guard let player else { return }
        if self.isPlaying {
            player.pause()
        } else {
            player.playImmediately(atRate: self.rate)
        }
        self.isPlaying.toggle()
    }

    func seek(to seconds: TimeInterval) {
        let time = max(0, min(seconds, self.duration))
        self.player?.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        self.currentTime = time
    }

    func skip(_ seconds: TimeInterval) {
        self.seek(to: self.currentTime + seconds)
    }

    func setRate(_ rate: Float) {
        self.rate = rate
        if self.isPlaying {
            self.player?.rate = rate
        }
    }

    func stop() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        self.player?.pause()
        self.player = nil
        self.timeObserver = nil
        self.currentTime = 0
        self.duration = 0
        self.isPlaying = false
    }

    deinit {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
    }
}

struct TimedTranscriptWorkspace: View {
    @State private var result: TranscriptionResult
    @StateObject private var player = TranscriptPlayer()
    let onChange: (TranscriptionResult) -> Void

    init(result: TranscriptionResult, onChange: @escaping (TranscriptionResult) -> Void) {
        _result = State(initialValue: result)
        self.onChange = onChange
    }

    private var hasMedia: Bool {
        self.result.mediaPath.map(FileManager.default.fileExists(atPath:)) ?? false
    }

    var body: some View {
        VStack(spacing: 0) {
            if self.hasMedia {
                self.playbackControls
                Divider()
            }

            if self.result.segments.isEmpty {
                ScrollView {
                    Text(self.result.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(self.result.segments.enumerated()), id: \.element.id) { index, segment in
                                self.segmentRow(index: index, segment: segment)
                                    .id(segment.id)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .onChange(of: self.activeSegmentID) { _, id in
                        if let id {
                            withAnimation { proxy.scrollTo(id, anchor: .center) }
                        }
                    }
                }
            }
        }
        .frame(minHeight: 280, maxHeight: 520)
        .background(.background.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.5), lineWidth: 1)
        }
        .onAppear { self.player.load(path: self.result.mediaPath, duration: self.result.duration) }
        .onDisappear { self.player.stop() }
    }

    private var activeSegmentID: UUID? {
        self.result.segments.first {
            self.player.currentTime >= $0.startTime && self.player.currentTime < $0.endTime
        }?.id
    }

    private var playbackControls: some View {
        VStack(spacing: 8) {
            Slider(
                value: Binding(
                    get: { self.player.currentTime },
                    set: { self.player.seek(to: $0) }
                ),
                in: 0...max(self.player.duration, self.result.duration, 0.1)
            )

            HStack(spacing: 14) {
                Text(Self.formatTime(self.player.currentTime))
                    .monospacedDigit()
                    .frame(width: 48, alignment: .leading)

                Spacer()

                Button { self.player.skip(-10) } label: {
                    Image(systemName: "gobackward.10")
                }
                .help("Back 10 seconds")

                Button { self.player.togglePlayback() } label: {
                    Image(systemName: self.player.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 18)
                }
                .help(self.player.isPlaying ? "Pause" : "Play")

                Button { self.player.skip(10) } label: {
                    Image(systemName: "goforward.10")
                }
                .help("Forward 10 seconds")

                Picker("Speed", selection: Binding(
                    get: { self.player.rate },
                    set: { self.player.setRate($0) }
                )) {
                    Text("0.75x").tag(Float(0.75))
                    Text("1x").tag(Float(1))
                    Text("1.25x").tag(Float(1.25))
                    Text("1.5x").tag(Float(1.5))
                    Text("2x").tag(Float(2))
                }
                .labelsHidden()
                .frame(width: 78)

                Spacer()

                Text(Self.formatTime(max(self.player.duration, self.result.duration)))
                    .monospacedDigit()
                    .frame(width: 48, alignment: .trailing)
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
        .padding(12)
    }

    private func segmentRow(index: Int, segment: TimedTranscriptSegment) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button(Self.formatTime(segment.startTime)) {
                self.player.seek(to: segment.startTime)
            }
            .buttonStyle(.plain)
            .font(.caption.monospacedDigit())
            .foregroundStyle(Color.accentColor)
            .frame(width: 52, alignment: .trailing)
            .help("Seek to \(Self.formatTime(segment.startTime))")

            TextEditor(text: Binding(
                get: { self.result.segments[index].text },
                set: { text in
                    var segments = self.result.segments
                    segments[index].text = text
                    self.result = self.result.replacingSegments(segments)
                    self.onChange(self.result)
                }
            ))
            .font(.body)
            .scrollContentBackground(.hidden)
            .frame(minHeight: 44)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(self.activeSegmentID == segment.id ? Color.accentColor.opacity(0.12) : Color.clear)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Transcript at \(Self.formatTime(segment.startTime))")
    }

    static func formatTime(_ seconds: TimeInterval) -> String {
        let value = max(0, Int(seconds.rounded(.down)))
        let hours = value / 3_600
        let minutes = value % 3_600 / 60
        let remainder = value % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, remainder)
            : String(format: "%d:%02d", minutes, remainder)
    }
}

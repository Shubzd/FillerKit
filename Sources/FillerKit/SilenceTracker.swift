import Foundation
import os

#if canImport(AVFAudio)
import AVFAudio
#endif

/// Finds silences in the audio itself, so pauses do not depend on how a speech
/// recognizer groups its words.
///
/// Give it every buffer in order, from a microphone tap or a file. It is safe to
/// report from the audio thread while reading from another.
///
/// The threshold follows the room. It sits 10 dB above the quietest level heard so
/// far, and stays between -50 and -36 dBFS, so it still works when a recording opens
/// with speech or the room is loud.
public final class SilenceTracker: Sendable {

    private struct State {
        var time: TimeInterval = 0
        var floor: Float = 0
        var silenceStart: TimeInterval?
        var silences: [TimeSpan] = []
    }

    /// Silences shorter than this are ignored, in seconds.
    public let minimumDuration: TimeInterval

    private let state = OSAllocatedUnfairLock(initialState: State())

    /// How fast the noise floor may rise, in decibels per second. Slow enough that
    /// speech does not count as noise, fast enough to recover from one dropout.
    private static let floorRise: Float = 3

    public init(minimumDuration: TimeInterval = 1) {
        self.minimumDuration = minimumDuration
    }

    /// Seconds of audio reported so far. Speech recognizers that listen to the same
    /// audio use this clock, not the time of day.
    public var time: TimeInterval { state.withLock { $0.time } }

    /// Silences so far, oldest first. Includes one still going on, once it is long
    /// enough.
    public var silences: [TimeSpan] {
        state.withLock { $0.silences + ongoingSilence(in: $0) }
    }

    /// Starts over for a new recording.
    public func reset() {
        state.withLock { $0 = State() }
    }

    /// Reports the level of the next buffer.
    ///
    /// - Parameters:
    ///   - rms: Root mean square of the samples, where full scale is 1.
    ///   - duration: Length of the buffer, in seconds.
    public func report(rms: Float, duration: TimeInterval) {
        guard rms.isFinite, duration.isFinite, duration > 0 else { return }
        let level = 20 * log10(max(rms, 1e-7))
        state.withLock { state in
            let start = state.time
            state.time += duration
            state.floor = min(level, state.floor + Self.floorRise * Float(duration))
            let threshold = min(-36, max(-50, state.floor + 10))

            if level < threshold {
                if state.silenceStart == nil { state.silenceStart = start }
            } else if let silenceStart = state.silenceStart {
                state.silenceStart = nil
                if start - silenceStart >= minimumDuration {
                    state.silences.append(TimeSpan(start: silenceStart, end: start))
                }
            }
        }
    }

    private func ongoingSilence(in state: State) -> [TimeSpan] {
        guard let start = state.silenceStart, state.time - start >= minimumDuration else { return [] }
        return [TimeSpan(start: start, end: state.time)]
    }
}

#if canImport(AVFAudio)
extension SilenceTracker {

    /// Reports the next buffer from a microphone tap or an audio file. Listens to
    /// the first channel.
    public func report(_ buffer: AVAudioPCMBuffer) {
        guard let rms = Self.rms(of: buffer) else { return }
        report(rms: rms, duration: Double(buffer.frameLength) / buffer.format.sampleRate)
    }

    private static func rms(of buffer: AVAudioPCMBuffer) -> Float? {
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return nil }

        func rms(_ sample: (Int) -> Float) -> Float {
            var sum: Float = 0
            for frame in 0..<frames {
                let value = sample(frame * buffer.stride)
                sum += value * value
            }
            return (sum / Float(frames)).squareRoot()
        }

        if let channels = buffer.floatChannelData { return rms { channels[0][$0] } }
        if let channels = buffer.int16ChannelData { return rms { Float(channels[0][$0]) / 32_768 } }
        if let channels = buffer.int32ChannelData { return rms { Float(channels[0][$0]) / 2_147_483_648 } }
        return nil
    }
}
#endif

import AVFAudio
import XCTest
import FillerKit

final class SilenceTrackerTests: XCTestCase {

    private let speech: Float = 0.05    // -26 dBFS
    private let quiet: Float = 0.0005   // -66 dBFS

    private func feed(_ tracker: SilenceTracker, _ rms: Float, seconds: Double, buffer: Double = 0.1) {
        for _ in 0..<Int((seconds / buffer).rounded()) { tracker.report(rms: rms, duration: buffer) }
    }

    func testFindsAPause() {
        // The size of the buffers must not matter.
        for buffer in [0.01, 0.0853, 0.1] {
            let tracker = SilenceTracker()
            feed(tracker, speech, seconds: 2, buffer: buffer)
            feed(tracker, quiet, seconds: 1.5, buffer: buffer)
            feed(tracker, speech, seconds: 2, buffer: buffer)
            feed(tracker, quiet, seconds: 0.5, buffer: buffer)   // too short to count
            feed(tracker, speech, seconds: 1, buffer: buffer)
            XCTAssertEqual(tracker.silences.count, 1)
            XCTAssertEqual(tracker.silences[0].start, 2, accuracy: 0.2)
            XCTAssertEqual(tracker.silences[0].end, 3.5, accuracy: 0.2)
            XCTAssertEqual(tracker.time, 7, accuracy: 0.2)
        }
    }

    func testOngoingSilenceIsIncludedOnceLongEnough() {
        let tracker = SilenceTracker()
        feed(tracker, speech, seconds: 1)
        feed(tracker, quiet, seconds: 0.5)
        XCTAssertTrue(tracker.silences.isEmpty)
        feed(tracker, quiet, seconds: 1)
        XCTAssertEqual(tracker.silences.count, 1)
        XCTAssertEqual(tracker.silences[0].duration, 1.5, accuracy: 0.001)
    }

    func testMinimumDuration() {
        let tracker = SilenceTracker(minimumDuration: 0.3)
        feed(tracker, speech, seconds: 1)
        feed(tracker, quiet, seconds: 0.5)
        feed(tracker, speech, seconds: 1)
        XCTAssertEqual(tracker.silences.count, 1)
    }

    func testAdaptsToANoisyRoom() {
        let tracker = SilenceTracker()
        let hum: Float = 0.006   // -44 dBFS, far above a quiet room
        feed(tracker, hum, seconds: 2)
        feed(tracker, speech, seconds: 5)
        feed(tracker, hum, seconds: 2)
        feed(tracker, speech, seconds: 1)
        XCTAssertEqual(tracker.silences.count, 2)
    }

    func testResetAndInvalidInput() {
        let tracker = SilenceTracker()
        feed(tracker, quiet, seconds: 3)
        tracker.reset()
        tracker.report(rms: .nan, duration: 1)
        tracker.report(rms: 0.1, duration: .infinity)
        tracker.report(rms: 0.1, duration: -1)
        XCTAssertEqual(tracker.time, 0)
        XCTAssertTrue(tracker.silences.isEmpty)
    }

    func testReadsAudioBuffers() throws {
        for (format, interleaved) in [(AVAudioCommonFormat.pcmFormatFloat32, false), (.pcmFormatInt16, true), (.pcmFormatInt32, false)] {
            let tracker = SilenceTracker()
            for amplitude in [0.1, 0, 0.1] {
                tracker.report(try tone(amplitude: amplitude, seconds: 2, format: format, interleaved: interleaved))
            }
            XCTAssertEqual(tracker.silences, [TimeSpan(start: 2, end: 4)])
        }
    }

    /// Two channels: the tone in the first, full-scale noise in the second.
    private func tone(
        amplitude: Double, seconds: Double, format: AVAudioCommonFormat, interleaved: Bool
    ) throws -> AVAudioPCMBuffer {
        let format = try XCTUnwrap(AVAudioFormat(
            commonFormat: format, sampleRate: 16_000, channels: 2, interleaved: interleaved))
        let frames = Int(seconds * 16_000)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)))
        buffer.frameLength = AVAudioFrameCount(frames)
        for channel in 0..<2 {
            for frame in 0..<frames {
                let value = channel == 0 ? amplitude * sin(Double(frame) * 0.2) : 0.9
                let index = frame * buffer.stride
                buffer.floatChannelData?[channel][index] = Float(value)
                buffer.int16ChannelData?[channel][index] = Int16(value * 32_767)
                buffer.int32ChannelData?[channel][index] = Int32(value * 2_147_483_647)
            }
        }
        return buffer
    }
}

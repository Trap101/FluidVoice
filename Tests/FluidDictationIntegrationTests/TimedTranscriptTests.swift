@testable import FluidVoice_Debug
import XCTest

final class TimedTranscriptTests: XCTestCase {
    func testTokensGroupAtSentenceBoundariesAndDurationLimit() {
        let tokens = [
            TimedTranscriptSegment(startTime: 0, endTime: 1, text: "Hello", confidence: 0.8),
            TimedTranscriptSegment(startTime: 1, endTime: 2, text: " world.", confidence: 1),
            TimedTranscriptSegment(startTime: 2, endTime: 8, text: " Next", confidence: 0.9),
            TimedTranscriptSegment(startTime: 8, endTime: 15, text: " section", confidence: 0.7),
        ]

        let groups = TimedTranscriptSegment.groupedTokens(tokens, maximumDuration: 12)

        XCTAssertEqual(groups.map(\.text), ["Hello world.", "Next section"])
        XCTAssertEqual(groups.map(\.startTime), [0, 2])
        XCTAssertEqual(groups.map(\.endTime), [2, 15])
        XCTAssertEqual(groups[0].confidence, 0.9, accuracy: 0.001)
    }

    func testLegacyResultDecodesWithoutTimingData() throws {
        let json = """
        {
          "text": "Legacy transcript",
          "confidence": 0.9,
          "duration": 12,
          "processingTime": 2,
          "fileName": "legacy.wav",
          "timestamp": 0
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        let result = try decoder.decode(TranscriptionResult.self, from: json)

        XCTAssertEqual(result.text, "Legacy transcript")
        XCTAssertTrue(result.segments.isEmpty)
        XCTAssertNil(result.mediaPath)
    }
}

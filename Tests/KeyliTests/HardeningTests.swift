import Testing
import Foundation
import AVFoundation
@testable import Keyli

@Suite("Hardening")
struct HardeningTests {
    @Test func soundSegmentsRejectNonFiniteAndHugeTimes() {
        #expect(!SoundSegment(startMs: .nan, endMs: 10).isValid)
        #expect(!SoundSegment(startMs: 0, endMs: .infinity).isValid)
        #expect(!SoundSegment(startMs: 1e300, endMs: nil).isValid)
        #expect(SoundSegment(startMs: 10, endMs: 120).isValid)
    }

    @Test func slicingNeverTrapsOnExtremeSegments() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800))
        buffer.frameLength = 4_800
        #expect(KeySoundEngine.makeSlice(of: buffer, segment: SoundSegment(startMs: 0, endMs: .infinity))?.frameLength == 4_800)
        #expect(KeySoundEngine.makeSlice(of: buffer, segment: SoundSegment(startMs: 1e300, endMs: nil)) == nil)
    }

    @Test func zipListingSizeIsParsed() {
        #expect(SoundPackLibrary.uncompressedSize(ofZipListing: "1 file, 3 bytes uncompressed, 3 bytes compressed:  0.0%") == 3)
        #expect(SoundPackLibrary.uncompressedSize(ofZipListing: "12 files, 734003200 bytes uncompressed, 1024 bytes compressed:  99.9%") == 734_003_200)
        #expect(SoundPackLibrary.uncompressedSize(ofZipListing: "garbage") == nil)
    }
}

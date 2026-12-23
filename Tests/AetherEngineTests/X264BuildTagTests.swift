import Foundation
import Testing
import AetherLibavcodec
@testable import AetherEngine

/// An H.264 High 4:4:4 Predictive film from x264 148 smeared on an Apple TV when the software path opened
/// it at 29 s: the decoder never saw the first picture's SEI that names the build.
@Suite("The x264 build of the first picture", .timeLimit(.minutes(3)))
struct X264BuildTagTests {

    private func build(in text: String) -> Int? {
        let bytes = Array(text.utf8)
        return bytes.withUnsafeBytes { X264BuildTag.build(in: $0) }
    }

    @Test("the build is read from the SEI text")
    func readsTheBuild() {
        #expect(build(in: "\u{0}\u{0}\u{1}\u{6}\u{5}x264 - core 148 r2643 5c65704 - H.264/MPEG-4 AVC codec") == 148)
        #expect(build(in: "x264 - core 164 r3108") == 164)
    }

    @Test("no build without the text or without digits after it")
    func noBuildWithoutTheText() {
        #expect(build(in: "Lavc60.31.102 libx265") == nil)
        #expect(build(in: "x264 - core r2643") == nil)
        #expect(build(in: "x264 - cor") == nil)
        #expect(build(in: "") == nil)
    }

    @Test("only H.264 4:4:4 profiles ask for the build")
    func onlyTheFourFourFourProfiles() {
        #expect(X264BuildTag.matters(codecID: AV_CODEC_ID_H264, profile: 244))
        #expect(X264BuildTag.matters(codecID: AV_CODEC_ID_H264, profile: 44 | 0x800))
        #expect(!X264BuildTag.matters(codecID: AV_CODEC_ID_H264, profile: 100))
        #expect(!X264BuildTag.matters(codecID: AV_CODEC_ID_H264, profile: 122))
        #expect(!X264BuildTag.matters(codecID: AV_CODEC_ID_H264, profile: -99))
        #expect(!X264BuildTag.matters(codecID: AV_CODEC_ID_HEVC, profile: 244))
    }

    @Test("the decoder option goes to H.264 only, and only with a build")
    func theDecoderOption() {
        #expect(X264BuildTag.decoderOption(codecID: AV_CODEC_ID_H264, build: 148) == "148")
        #expect(X264BuildTag.decoderOption(codecID: AV_CODEC_ID_H264, build: nil) == nil)
        #expect(X264BuildTag.decoderOption(codecID: AV_CODEC_ID_H264, build: -1) == nil)
        #expect(X264BuildTag.decoderOption(codecID: AV_CODEC_ID_HEVC, build: 148) == nil)
    }

    @Test("libavcodec's H.264 decoder takes the option")
    func libavcodecTakesTheOption() throws {
        let codec = try #require(avcodec_find_decoder(AV_CODEC_ID_H264))
        var context = avcodec_alloc_context3(codec)
        defer { avcodec_free_context(&context) }
        var options: OpaquePointer?
        av_dict_set(&options, X264BuildTag.decoderOptionName, "148", 0)
        defer { av_dict_free(&options) }
        #expect(avcodec_open2(context, codec, &options) >= 0)
        #expect(av_dict_count(options) == 0, "an option the decoder does not know is handed back unused")
    }

    private struct Read: Equatable {
        let streamIndex: Int32
        let pts: Int64
        let dts: Int64
        let size: Int32
    }

    private func openTinyStream(profile: Int32?) throws -> Demuxer {
        let demuxer = Demuxer()
        try demuxer.open(reader: TinyTransportStreamFixture.LiveReader(), formatHint: "mpegts")
        if let profile {
            _ = demuxer.withStream(at: demuxer.videoStreamIndex) { $0.pointee.codecpar?.pointee.profile = profile }
        }
        return demuxer
    }

    private func reads(_ demuxer: Demuxer, _ count: Int) throws -> [Read] {
        var out: [Read] = []
        while out.count < count, let read = try demuxer.readPacket() {
            out.append(Read(streamIndex: read.pointee.stream_index, pts: read.pointee.pts,
                            dts: read.pointee.dts, size: read.pointee.size))
            var packet: UnsafeMutablePointer<AVPacket>? = read
            trackedPacketFree(&packet)
        }
        return out
    }

    @Test("the look at a 4:4:4 stream finds the build and the reader still gets every packet, in order")
    func theLookConsumesNothing() throws {
        let plain = try openTinyStream(profile: nil)
        defer { plain.close() }
        let expected = try reads(plain, 12)
        #expect(expected.count == 12)

        let demuxer = try openTinyStream(profile: 244)
        defer { demuxer.close() }
        let build = try #require(demuxer.x264BuildOfFirstPicture(streamIndex: demuxer.videoStreamIndex))
        #expect(build > 0)
        #expect(demuxer.x264BuildOfFirstPicture(streamIndex: demuxer.videoStreamIndex) == build)
        #expect(try reads(demuxer, 12) == expected, "the look changed what the decoder reads")
    }

    @Test("a stream outside the 4:4:4 profiles is not looked at")
    func otherProfilesAreNotLookedAt() throws {
        let demuxer = try openTinyStream(profile: nil)
        defer { demuxer.close() }
        #expect(demuxer.x264BuildOfFirstPicture(streamIndex: demuxer.videoStreamIndex) == nil)
        #expect(demuxer.x264BuildOfFirstPicture(streamIndex: -1) == nil)
        #expect(demuxer.x264BuildOfFirstPicture(streamIndex: 99) == nil)
    }
}

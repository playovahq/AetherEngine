import Foundation
import Testing
import AetherLibavcodec
@testable import AetherEngine

/// A software live session without a ring switches its audio in place: the direct read loop keeps the
/// recent past of every other audio track, and a pick starts the new track just past the clock.
@Suite("Live audio switch without a ring")
struct LiveAudioSwitchWithoutRingTests {

    private func packet(pts: Int64) -> UnsafeMutablePointer<AVPacket> {
        let packet = av_packet_alloc()!
        _ = av_new_packet(packet, 4)
        packet.pointee.pts = pts
        return packet
    }

    @Test("the backlog keeps the last seconds of another track and hands over what lies past the clock",
          .timeLimit(.minutes(3)))
    func backlogKeepsTheRecentPast() {
        let backlog = LiveSoundBacklog()
        for step in 0..<200 {
            var original: UnsafeMutablePointer<AVPacket>? = packet(pts: Int64(step))
            backlog.keep(original!, stream: 2, seconds: Double(step) * 0.1)
            av_packet_free(&original)
        }
        let window = LiveSoundBacklog.windowSeconds
        #expect(window > AudioLookaheadPolicy.targetLeadSeconds, "it reaches back past the audio the loop read ahead")
        #expect(backlog.count <= Int(window / 0.1) + 1, "older packets are let go")
        #expect(backlog.take(stream: 3, from: 0).isEmpty, "a track never kept hands over nothing")

        let taken = backlog.take(stream: 2, from: 19.0)
        #expect(taken.map { $0.pointee.pts } == Array(190..<200).map(Int64.init), "from the asked time on, oldest first")
        for item in taken {
            var owned: UnsafeMutablePointer<AVPacket>? = item
            av_packet_free(&owned)
        }
        #expect(backlog.count == 0, "taking a track empties what was kept of it")
    }

    @Test("a packet without a usable time is not kept", .timeLimit(.minutes(3)))
    func untimedPacketIsNotKept() {
        let backlog = LiveSoundBacklog()
        var original: UnsafeMutablePointer<AVPacket>? = packet(pts: 1)
        backlog.keep(original!, stream: 2, seconds: .nan)
        av_packet_free(&original)
        #expect(backlog.count == 0)
    }

    @Test("a kept packet is moved onto the folded timeline, so a switch does not queue it a seam away from the clock",
          .timeLimit(.minutes(3)))
    func keptPacketsAreFolded() throws {
        let backlog = LiveSoundBacklog()
        var original: UnsafeMutablePointer<AVPacket>? = packet(pts: 90_000 * 357)
        original?.pointee.dts = 90_000 * 357
        backlog.keep(original!, stream: 2, seconds: 10, offsetTicks: 90_000 * 347)
        #expect(original!.pointee.pts == Int64(90_000 * 357), "the caller's packet stays as it was")
        av_packet_free(&original)
        var taken = backlog.take(stream: 2, from: 9).first
        #expect(try #require(taken).pointee.pts == 90_000 * 10)
        #expect(try #require(taken).pointee.dts == 90_000 * 10)
        av_packet_free(&taken)
    }

    @Test("one packet stamped far ahead does not keep every later one", .timeLimit(.minutes(3)))
    func packetStampedAheadDoesNotHoldTheWindow() {
        let backlog = LiveSoundBacklog()
        for step in 0..<1000 {
            var original: UnsafeMutablePointer<AVPacket>? = packet(pts: Int64(step))
            backlog.keep(original!, stream: 2, seconds: step == 100 ? 5000 : Double(step) * 0.1)
            av_packet_free(&original)
        }
        #expect(backlog.count <= Int(LiveSoundBacklog.windowSeconds / 0.1) + 1)
    }

    @MainActor
    @Test("a session that is not live switches nothing in place, so the caller rebuilds", .timeLimit(.minutes(3)))
    func onlyALiveSessionSwitchesInPlace() async throws {
        let host = SoftwarePlaybackHost()
        #expect(!host.switchesLiveAudioInPlace)
        #expect(!host.canSwitchLiveAudioInPlace(to: 1))
        if case .unavailable = await host.switchLiveAudioInPlace(to: 1) {} else {
            Issue.record("an idle host must refuse the in-place switch")
        }
        let engine = try AetherEngine()
        #expect(!engine.switchesAudioInPlace, "nothing loaded")
    }
}

@Suite("Live audio pick before the clock starts")
struct LiveAudioPickBeforeTheClockTests {

    @MainActor
    @Test("an idle host neither switches once the clock starts nor waits for a clock", .timeLimit(.minutes(3)))
    func idleHostDoesNotWait() async {
        let host = SoftwarePlaybackHost()
        #expect(!host.canSwitchLiveAudioInPlaceOnceTheClockStarts(to: 1))
        #expect(await host.clockStarts(within: 0.05) == false)
    }

    @MainActor
    @Test("a cancelled wait for the clock ends at once", .timeLimit(.minutes(3)))
    func cancelledWaitEnds() async {
        let host = SoftwarePlaybackHost()
        let wait = Task { @MainActor in await host.clockStarts(within: 60) }
        wait.cancel()
        #expect(await wait.value == false)
    }
}

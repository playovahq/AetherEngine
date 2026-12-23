import Testing
@testable import AetherEngine

/// An AC-3 dub whose first packet is at 16.91 s, chosen in place at 28.5 s, then a seek to 0: AVPlayer
/// completed at 16.91 s, the recovery held the clock at 0 for four waits and reported a 16 s stall.
@Suite("A seek before a late audio start", .timeLimit(.minutes(3)))
struct SeekLateAudioStartTests {

    private func start(_ audio: Double, video: Double = 0) -> HLSSegmentProducer.LateAudioStart? {
        .init(videoSeconds: video, audioSeconds: audio)
    }

    @Test("a seek before the audio start lands where the audio begins")
    func landingAtAudioStartCounts() {
        #expect(AetherEngine.seekLandedAtLateAudioStart(
            rendered: 16.91, target: 0, start: start(16.91), renderedAtSeekStart: 28.5, playedSinceSeek: 0.06))
        #expect(AetherEngine.seekLandedAtLateAudioStart(
            rendered: 16.4, target: 0, start: start(16.91), renderedAtSeekStart: 28.5, playedSinceSeek: 0.06))
    }

    @Test("an item that played on past the audio start still counts, within the time since the seek")
    func playingPastAudioStartCounts() {
        #expect(AetherEngine.seekLandedAtLateAudioStart(
            rendered: 21.0, target: 0, start: start(16.91), renderedAtSeekStart: 28.5, playedSinceSeek: 4.5))
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 21.0, target: 0, start: start(16.91), renderedAtSeekStart: 28.5, playedSinceSeek: 1.0))
    }

    @Test("the pinned pre-seek playhead is never a landing")
    func pinnedPlayheadIsNotALanding() {
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 28.5, target: 0, start: start(16.91), renderedAtSeekStart: 28.5, playedSinceSeek: 12))
    }

    @Test("a target the audio already covers keeps the exact landing rule")
    func targetInsideAudioIsLeftToTheExactRule() {
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 28.05, target: 28.028, start: start(28.046), renderedAtSeekStart: 40, playedSinceSeek: 0.1))
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 16.91, target: 0, start: nil, renderedAtSeekStart: 28.5, playedSinceSeek: 0.1))
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 10, target: 0, start: start(16.91), renderedAtSeekStart: 28.5, playedSinceSeek: 0.1))
    }

    @Test("a seek to the head right after opening lands at the audio start the playhead already stood near")
    func headSeekRightAfterOpeningCounts() {
        #expect(AetherEngine.seekLandedAtLateAudioStart(
            rendered: 1.70, target: 0, start: start(1.70), renderedAtSeekStart: 1.70, playedSinceSeek: 0.12))
        #expect(AetherEngine.seekLandedAtLateAudioStart(
            rendered: 1.70, target: 0, start: start(1.70), renderedAtSeekStart: 2.2, playedSinceSeek: 0.12))
        #expect(AetherEngine.seekLandedAtLateAudioStart(
            rendered: 1.70, target: 0, start: start(1.70), renderedAtSeekStart: 0.28, playedSinceSeek: 0.12))
    }

    @Test("a playhead that stayed past the audio start is still not a landing")
    func pinnedPlayheadPastTheAudioStartIsNotALanding() {
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 3.0, target: 0, start: start(1.70), renderedAtSeekStart: 3.0, playedSinceSeek: 2))
    }

    @Test("the audio of a restart right behind its picture is no late start, so a pinned playhead there is no landing")
    func restartIsNotALateStart() {
        #expect(start(96.03, video: 96.0) == nil)
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 96.5, target: 60, start: start(96.03, video: 96.0), renderedAtSeekStart: 96.5, playedSinceSeek: 8))
    }

    @Test("a producer whose picture begins after the target does not answer for it")
    func producerPastTheTargetDoesNotAnswer() {
        #expect(!AetherEngine.seekLandedAtLateAudioStart(
            rendered: 16.91, target: 0, start: start(16.91, video: 10), renderedAtSeekStart: 28.5, playedSinceSeek: 0.1))
    }

    @Test("a duration reads as seconds")
    func durationReadsAsSeconds() {
        #expect(AetherEngine.seconds(of: .milliseconds(1500)) == 1.5)
    }
}

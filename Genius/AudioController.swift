import Foundation
import AVFoundation
import Observation

@MainActor
@Observable
final class AudioController: NSObject {
    static let shared = AudioController()
    private override init() {}
    
    @ObservationIgnored private let audioSession = AVAudioSession.sharedInstance()
    @ObservationIgnored private var audioRecorder: AVAudioRecorder?
    @ObservationIgnored private var audioPlayer: AVAudioPlayer?
    private(set) var recordingURL: URL?
    
    // MARK: - Recording
    func startRecording() async throws {
        try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try audioSession.setActive(true)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("recording-\(UUID().uuidString).m4a")
        audioRecorder = try AVAudioRecorder(url: url, settings: settings)
        recordingURL = url
        audioRecorder?.delegate = self
        audioRecorder?.record()
    }
    
    func stopRecording() async {
        audioRecorder?.stop()
        try? audioSession.setActive(false)
        audioRecorder = nil
    }
    
    // MARK: - Playback
    func playAudio(from url: URL) async throws {
        let data = try Data(contentsOf: url)
        audioPlayer = try AVAudioPlayer(data: data)
        audioPlayer?.prepareToPlay()
        audioPlayer?.play()
    }
    
    func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
    }
}

extension AudioController: AVAudioRecorderDelegate {}

/*
 Info.plist permissions required:
 - Privacy - Microphone Usage Description (NSMicrophoneUsageDescription)
 - Privacy - Media Library Usage Description (NSAppleMusicUsageDescription) if audio is to be played from library
*/


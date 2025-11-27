import Foundation
import SwiftUI

struct Message: Identifiable, Equatable {
    enum Role: String, Codable { case user, ai }
    let id: UUID
    let role: Role
    var content: String
    var audioURL: URL?
}

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var isRecording = false
    @Published var isLoading = false
    @Published var error: String?
    
    private let network = NetworkManager.shared
    private let audio = AudioController.shared
    private var token: String? { network.token }
    
    // MARK: - Send Text Message
    func sendText(_ text: String) async {
        guard let token = token else {
            error = "Missing token."
            return
        }
        let userMsg = Message(id: UUID(), role: .user, content: text, audioURL: nil)
        messages.append(userMsg)
        isLoading = true
        do {
            let aiResponse = try await withCheckedThrowingContinuation { cont in
                network.sendMessage(text, token: token) { result in
                    cont.resume(with: result)
                }
            }
            let aiMsg = Message(id: UUID(), role: .ai, content: aiResponse, audioURL: nil)
            messages.append(aiMsg)
            await synthesizeAndAttachAudio(for: aiMsg)
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
    
    // MARK: - Record & Transcribe Audio
    func startRecording() async {
        do {
            try await audio.startRecording()
            isRecording = true
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    func stopRecordingAndTranscribe() async {
        await audio.stopRecording()
        isRecording = false
        guard let url = audio.recordingURL, let token = token else { return }
        isLoading = true
        do {
            let text = try await withCheckedThrowingContinuation { cont in
                network.transcribeAudio(fileURL: url, token: token) { result in
                    cont.resume(with: result)
                }
            }
            await sendText(text)
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
    
    // MARK: - Synthesize TTS and Attach Audio
    func synthesizeAndAttachAudio(for message: Message) async {
        guard message.role == .ai, let token = token else { return }
        do {
            let audioURL = try await withCheckedThrowingContinuation { cont in
                network.tts(text: message.content, token: token) { result in
                    cont.resume(with: result)
                }
            }
            if let idx = messages.firstIndex(where: { $0.id == message.id }) {
                messages[idx].audioURL = audioURL
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    // MARK: - Play Audio (AI message)
    func playAudio(for message: Message) async {
        guard let url = message.audioURL else { return }
        do {
            try await audio.playAudio(from: url)
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    // MARK: - Upload PDF
    func uploadPDF(_ url: URL) async {
        guard let token = token else { return }
        isLoading = true
        do {
            try await withCheckedThrowingContinuation { cont in
                network.uploadPDF(fileURL: url, token: token) { result in
                    cont.resume(with: result)
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
    
    // MARK: - Login
    func loginIfNeeded() async -> Bool {
        if token != nil { return true }
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await withCheckedThrowingContinuation { cont in
                network.login { result in
                    cont.resume(with: result)
                }
            }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
    
    func clearError() { error = nil }
}

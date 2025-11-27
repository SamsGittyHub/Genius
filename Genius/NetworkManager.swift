import Foundation
import UIKit

@MainActor
final class NetworkManager {
    static let shared = NetworkManager()
    private init() {}
    
    private let baseURL = "http://<MY_LOCAL_IP>:8000"
    private let tokenKey = "auth_token"
    
    // MARK: - Token Storage
    var token: String? {
        get { UserDefaults.standard.string(forKey: tokenKey) }
        set { UserDefaults.standard.setValue(newValue, forKey: tokenKey) }
    }

    // MARK: - Auth
    func login(completion: @escaping (Result<String, Error>) -> Void) {
        let url = URL(string: "\(baseURL)/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload = [:] as [String: String]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error = error { return completion(.failure(error)) }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let token = json["access_token"] as? String else {
                return completion(.failure(NSError(domain: "ParseError", code: 0)))
            }
            self.token = token
            completion(.success(token))
        }.resume()
    }

    // MARK: - Chat
    func sendMessage(_ message: String, token: String, completion: @escaping (Result<String, Error>) -> Void) {
        let url = URL(string: "\(baseURL)/chat")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: String] = ["message": message, "token": token]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error = error { return completion(.failure(error)) }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let response = json["response"] as? String else {
                return completion(.failure(NSError(domain: "ParseError", code: 0)))
            }
            completion(.success(response))
        }.resume()
    }

    // MARK: - Transcribe Audio (multipart/form-data)
    func transcribeAudio(fileURL: URL, token: String, completion: @escaping (Result<String, Error>) -> Void) {
        uploadFile(endpoint: "/transcribe", fileURL: fileURL, fieldName: "audio", token: token, responseKey: "text", completion: completion)
    }

    // MARK: - Text-to-Speech (TTS)
    func tts(text: String, token: String, completion: @escaping (Result<URL, Error>) -> Void) {
        let url = URL(string: "\(baseURL)/tts")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: String] = ["text": text, "token": token]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error = error { return completion(.failure(error)) }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let urlString = json["audio_url"] as? String,
                  let audioURL = URL(string: urlString) else {
                return completion(.failure(NSError(domain: "ParseError", code: 0)))
            }
            completion(.success(audioURL))
        }.resume()
    }

    // MARK: - Upload PDF (multipart/form-data)
    func uploadPDF(fileURL: URL, token: String, completion: @escaping (Result<Void, Error>) -> Void) {
        uploadFile(endpoint: "/upload_pdf", fileURL: fileURL, fieldName: "pdf", token: token, responseKey: nil) { (result: Result<String, Error>) in
            switch result {
            case .success: completion(.success(()))
            case .failure(let error): completion(.failure(error))
            }
        }
    }

    // MARK: - Multipart Helper
    private func uploadFile(endpoint: String, fileURL: URL, fieldName: String, token: String, responseKey: String?, completion: @escaping (Result<String, Error>) -> Void) {
        let url = URL(string: "\(baseURL)\(endpoint)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        var body = Data()
        
        // Token field
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"token\"\r\n\r\n".data(using: .utf8)!)
        body.append("\(token)\r\n".data(using: .utf8)!)
        
        // File field
        let filename = fileURL.lastPathComponent
        let mimetype = fieldName == "pdf" ? "application/pdf" : "audio/m4a"
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimetype)\r\n\r\n".data(using: .utf8)!)
        if let fileData = try? Data(contentsOf: fileURL) {
            body.append(fileData)
        }
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        
        request.httpBody = body
        URLSession.shared.uploadTask(with: request, from: body) { data, _, error in
            if let error = error { return completion(.failure(error)) }
            guard let data = data else {
                return completion(.failure(NSError(domain: "NoData", code: 0)))
            }
            guard let responseKey = responseKey else {
                // If no responseKey, just treat as success
                return completion(.success("OK"))
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let value = json[responseKey] as? String {
                completion(.success(value))
            } else {
                completion(.failure(NSError(domain: "ParseError", code: 0)))
            }
        }.resume()
    }
}

// Data extension for multipart
private extension Data {
    mutating func append(_ string: String) {
        if let data = string.data(using: .utf8) {
            append(data)
        }
    }
}

//
// AIClient.swift
// MultiAIContext
//

import Foundation

enum AIModel {
    case openAI
    case anthropic
}

import Foundation

class AIClient {
    func sendMessage(to model: AIModel, message: String, history: [ChatMessage], completion: @escaping (String) -> Void) {
        switch model {
        case .openAI:
            sendOpenAI(message: message, history: history, completion: completion)
        case .anthropic:
            sendAnthropic(message: message, history: history, completion: completion)
        }
    }
    
    private func sendOpenAI(message: String, history: [ChatMessage], completion: @escaping (String) -> Void) {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else { return }
        
        var apiMessages = history.map { ["role": $0.isUser ? "user" : "assistant", "content": $0.text] }
        apiMessages.append(["role": "user", "content": message])
        
        let json: [String: Any] = [
            "model": "gpt-3.5-turbo",
            "messages": apiMessages
        ]
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(APIKeys.openAI)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: json)
        
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let first = choices.first,
                  let msg = first["message"] as? [String: Any],
                  let content = msg["content"] as? String else {
                completion("Error: Failed to parse OpenAI")
                return
            }
            completion(content)
        }.resume()
    }
    
    // MARK: - Anthropic (Reverted to your original working logic)
    private func sendAnthropic(message: String, history: [ChatMessage], completion: @escaping (String) -> Void) {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            completion("Error: Invalid URL")
            return
        }
        
        // Map history + current message
        var anthropicMessages = history.map { AnthropicMessage(role: $0.isUser ? "user" : "assistant", content: $0.text) }
        anthropicMessages.append(AnthropicMessage(role: "user", content: message))
        
        // Reverted to your exact working model name from the start
        let body = AnthropicRequest(
            model: "claude-opus-4-6",
            max_tokens: 500,
            messages: anthropicMessages
        )
        
        do {
            let data = try JSONEncoder().encode(body)
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(APIKeys.anthropic, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            request.httpBody = data
            
            URLSession.shared.dataTask(with: request) { data, _, error in
                if let error = error {
                    completion("Error: Network failure")
                    return
                }
                
                guard let data = data else {
                    completion("Error: No data")
                    return
                }
                
                do {
                    // Reverted to your exact original Response/Content decoding
                    let resp = try JSONDecoder().decode(AnthropicResponse.self, from: data)
                    let text = resp.content.first?.text ?? ""
                    completion(text.isEmpty ? "Error: Empty response" : text)
                } catch {
                    print("Anthropic JSON parse error: \(error)")
                    completion("Error: Parsing failure")
                }
            }.resume()
        } catch {
            completion("Error: JSON encoding failed")
        }
    }
}

// MARK: - Anthropic Request/Response
struct AnthropicRequest: Codable {
    let model: String
    let max_tokens: Int
    let messages: [AnthropicMessage]
}

struct AnthropicMessage: Codable {
    let role: String
    let content: String
}

struct AnthropicResponse: Codable {
    let model: String
    let id: String
    let type: String
    let role: String
    let content: [AnthropicContent]
}

struct AnthropicContent: Codable {
    let type: String
    let text: String
}

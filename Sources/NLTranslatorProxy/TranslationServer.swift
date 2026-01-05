import Foundation
import NaturalLanguage

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

actor TranslationServer {
    private let port: Int
    private let translator: NLTranslator
    
    init(port: Int = 8765) {
        self.port = port
        self.translator = NLTranslator()
    }
    
    func start() async {
        print("🚀 NLTranslator Proxy 启动在 http://localhost:\(port)")
        print("📝 API 端点:")
        print("   POST /translate - 翻译文本")
        print("   GET  /health    - 健康检查")
        print("   GET  /models    - 列出可用模型")
        
        do {
            let server = try await HTTPServer(port: port, handler: handleRequest)
            try await server.run()
        } catch {
            print("❌ 服务器启动失败: \(error)")
        }
    }
    
    private func handleRequest(_ request: HTTPRequest) async -> HTTPResponse {
        switch (request.method, request.path) {
        case ("POST", "/translate"):
            return await handleTranslate(request)
        case ("POST", "/v1/chat/completions"):
            // OpenAI 兼容接口 - 用于 epub-translator-web
            return await handleChatCompletions(request)
        case ("GET", "/health"):
            return handleHealth()
        case ("GET", "/models"):
            return handleModels()
        default:
            return HTTPResponse(
                statusCode: 404,
                body: ["error": "Not Found"]
            )
        }
    }
    
    private func handleTranslate(_ request: HTTPRequest) async -> HTTPResponse {
        guard let body = request.body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let text = json["text"] as? String,
              let targetLanguage = json["targetLanguage"] as? String else {
            return HTTPResponse(
                statusCode: 400,
                body: ["error": "Invalid request. Required: text, targetLanguage. Optional: sourceLanguage"]
            )
        }
        
        let sourceLanguage = json["sourceLanguage"] as? String
        
        do {
            let result = try await translator.translate(
                text: text,
                from: sourceLanguage,
                to: targetLanguage
            )
            
            return HTTPResponse(
                statusCode: 200,
                body: [
                    "translatedText": result,
                    "sourceLanguage": sourceLanguage,
                    "targetLanguage": targetLanguage
                ]
            )
        } catch {
            return HTTPResponse(
                statusCode: 500,
                body: ["error": error.localizedDescription]
            )
        }
    }
    
    private func handleChatCompletions(_ request: HTTPRequest) async -> HTTPResponse {
        guard let body = request.body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let messages = json["messages"] as? [[String: String]] else {
            return HTTPResponse(
                statusCode: 400,
                body: ["error": "Invalid request. Required: messages"]
            )
        }
        
        // Extract the last user message
        guard let lastUserMessage = messages.last(where: { $0["role"] == "user" })?["content"] else {
            return HTTPResponse(
                statusCode: 400,
                body: ["error": "No user message found"]
            )
        }
        
        // OpenAI translation request often includes "Translate the following text to Language"
        // Here we attempt to extract the target language and the text to translate.
        // For epub-translator-web, it sends a system prompt with the target language.
        
        var targetLanguage = "Chinese" // Default
        if let systemMessage = messages.first(where: { $0["role"] == "system" })?["content"] {
            if systemMessage.contains("Translate the following text to") {
                // Heuristic extraction
                let words = systemMessage.components(separatedBy: " ")
                if let toIndex = words.firstIndex(of: "to"), toIndex + 1 < words.count {
                    targetLanguage = words[toIndex + 1].trimmingCharacters(in: .punctuationCharacters)
                }
            }
        }
        
        do {
            let result = try await translator.translate(
                text: lastUserMessage,
                to: targetLanguage
            )
            
            let responseBody: [String: Any] = [
                "id": "chatcmpl-\(UUID().uuidString)",
                "object": "chat.completion",
                "created": Int(Date().timeIntervalSince1970),
                "model": json["model"] as? String ?? "nltranslator",
                "choices": [
                    [
                        "index": 0,
                        "message": [
                            "role": "assistant",
                            "content": result
                        ],
                        "finish_reason": "stop"
                    ]
                ]
            ]
            
            return HTTPResponse(
                statusCode: 200,
                body: responseBody
            )
        } catch {
            return HTTPResponse(
                statusCode: 500,
                body: ["error": error.localizedDescription]
            )
        }
    }
    
    private func handleHealth() -> HTTPResponse {
        return HTTPResponse(
            statusCode: 200,
            body: [
                "status": "ok",
                "service": "NLTranslator Proxy",
                "version": "1.0.0"
            ]
        )
    }
    
    private func handleModels() -> HTTPResponse {
        let models = NLTranslator.supportedLanguagePairs()
        return HTTPResponse(
            statusCode: 200,
            body: [
                "models": models.map { pair in
                    [
                        "id": "nltranslator:\(pair.source)-\(pair.target)",
                        "object": "model",
                        "owned_by": "apple",
                        "sourceLanguage": pair.source,
                        "targetLanguage": pair.target
                    ]
                }
            ]
        )
    }
}

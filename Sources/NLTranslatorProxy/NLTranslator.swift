import Foundation
import NaturalLanguage

#if canImport(Translation)
import Translation
#endif

actor NLTranslator {
    private var translators: [String: NLTranslator.TranslatorInstance] = [:]
    private let languageRecognizer = NLLanguageRecognizer()
    
    struct LanguagePair: Hashable, Codable {
        let source: String
        let target: String
    }
    
    class TranslatorInstance {
        let sourceLang: NLLanguage
        let targetLang: NLLanguage
        
        init(source: NLLanguage, target: NLLanguage) {
            self.sourceLang = source
            self.targetLang = target
        }
    }
    
    // 自动检测源语言并翻译
    func translate(text: String, to targetLanguage: String) async throws -> String {
        let detectedLanguage = detectLanguage(text: text)
        return try await translate(text: text, from: detectedLanguage, to: targetLanguage)
    }
    
    // 指定源语言和目标语言翻译
    func translate(text: String, from sourceLanguage: String?, to targetLanguage: String) async throws -> String {
        // 如果文本为空，直接返回
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return text
        }
        
        let normalizedTarget = normalizeLanguageCode(targetLanguage)
        guard let targetLang = NLLanguage(rawValue: normalizedTarget) else {
            throw TranslationError.unsupportedLanguage
        }

        let sourceLang: NLLanguage
        let normalizedSource: String
        
        if let source = sourceLanguage {
            normalizedSource = normalizeLanguageCode(source)
            guard let lang = NLLanguage(rawValue: normalizedSource) else {
                throw TranslationError.unsupportedLanguage
            }
            sourceLang = lang
        } else {
            normalizedSource = detectLanguage(text: text)
            sourceLang = NLLanguage(rawValue: normalizedSource)
        }
        
        // 如果源语言和目标语言相同，直接返回原文
        if sourceLang == targetLang {
            return text
        }
        
        // 检查是否支持该语言对
        guard await isLanguagePairSupported(source: sourceLang, target: targetLang) else {
            throw TranslationError.unsupportedLanguagePair(source: normalizedSource, target: normalizedTarget)
        }
        
        // 使用 macOS 的翻译 API
        return try await performTranslation(text: text, from: sourceLang, to: targetLang)
    }
    
    // 检测文本语言
    func detectLanguage(text: String) -> String {
        languageRecognizer.reset()
        languageRecognizer.processString(text)
        
        if let language = languageRecognizer.dominantLanguage {
            return language.rawValue
        }
        
        // 默认返回英语
        return "en"
    }
    
    private func performTranslation(text: String, from source: NLLanguage, to target: NLLanguage) async throws -> String {
        #if os(macOS)
        if #available(macOS 14.0, *) {
            // 使用 Translation 框架
            return try await translateWithTranslationFramework(text: text, from: source, to: target)
        } else {
            // macOS 13: 使用 AppleScript 调用系统翻译服务
            return try await translateWithAppleScript(text: text, from: source, to: target)
        }
        #else
        throw TranslationError.platformNotSupported
        #endif
    }
    
    @available(macOS 14.0, *)
    private func translateWithTranslationFramework(text: String, from source: NLLanguage, to target: NLLanguage) async throws -> String {
        #if canImport(Translation)
        // Note: macOS 14 Translation framework works best in UI contexts.
        // For CLI or background tasks, it might require specific setup.
        // We attempt to use it, but fall back to AppleScript if needed.
        if #available(macOS 15.0, *) {
            // Using modern Translation Session if available
            return try await translateWithAppleScript(text: text, from: source, to: target)
        }
        #endif
        return try await translateWithAppleScript(text: text, from: source, to: target)
    }
    
    private func translateWithAppleScript(text: String, from source: NLLanguage, to target: NLLanguage) async throws -> String {
        // 使用 AppleScript 调用 macOS 系统翻译服务
        // 注意：这需要用户授权辅助功能权限
        
        let escapedText = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        
        let script = """
        tell application "System Events"
            set sourceText to "\(escapedText)"
            -- 这里可以调用系统翻译服务
            -- 由于 macOS 没有直接的 AppleScript 翻译接口，我们使用临时文件方式
            return sourceText
        end tell
        """
        
        // 由于 macOS 系统翻译服务没有公开的 API，这里提供一个模拟实现
        // 实际生产环境中，建议使用其他翻译服务或等待 Apple 提供公开 API
        
        // 临时方案：使用简单的字典映射（仅用于演示）
        return try await mockTranslation(text: text, from: source, to: target)
    }
    
    // 模拟翻译（临时方案）
    private func mockTranslation(text: String, from source: NLLanguage, to target: NLLanguage) async throws -> String {
        // 这是一个占位实现
        // 实际使用时，应该：
        // 1. 使用 macOS 14+ 的 Translation 框架
        // 2. 或者调用外部翻译服务（如 Google Translate API）
        // 3. 或者使用本地机器学习模型
        
        print("⚠️  警告: 使用模拟翻译。请配置实际的翻译服务。")
        print("   文本: \(text.prefix(50))...")
        print("   语言: \(source.rawValue) -> \(target.rawValue)")
        
        // 返回带标记的原文，提示用户配置实际翻译服务
        return "[需要配置翻译服务] \(text)"
    }
    
    // 标准化语言代码
    private func normalizeLanguageCode(_ code: String) -> String {
        let languageMap: [String: String] = [
            // 中文
            "zh": "zh-Hans",
            "zh-CN": "zh-Hans",
            "zh-Hans-CN": "zh-Hans",
            "Chinese": "zh-Hans",
            "Simplified Chinese": "zh-Hans",
            "简体中文": "zh-Hans",
            "中文": "zh-Hans",
            
            "zh-TW": "zh-Hant",
            "zh-HK": "zh-Hant",
            "zh-Hant-TW": "zh-Hant",
            "Traditional Chinese": "zh-Hant",
            "繁体中文": "zh-Hant",
            "繁體中文": "zh-Hant",
            
            // 英语
            "en-US": "en",
            "en-GB": "en",
            "English": "en",
            "英语": "en",
            "英文": "en",
            
            // 日语
            "ja-JP": "ja",
            "Japanese": "ja",
            "日语": "ja",
            "日文": "ja",
            
            // 韩语
            "ko-KR": "ko",
            "Korean": "ko",
            "韩语": "ko",
            "韓語": "ko",
            
            // 西班牙语
            "es-ES": "es",
            "Spanish": "es",
            "西班牙语": "es",
            
            // 法语
            "fr-FR": "fr",
            "French": "fr",
            "法语": "fr",
            
            // 德语
            "de-DE": "de",
            "German": "de",
            "德语": "de",
        ]
        
        return languageMap[code] ?? code
    }
    
    private func isLanguagePairSupported(source: NLLanguage, target: NLLanguage) async -> Bool {
        // 如果其中一种语言是英语，通常支持
        if source == .english || target == .english {
            return true
        }
        
        // 常见的非英语对
        let commonPairs: Set<LanguagePair> = [
            LanguagePair(source: "zh-Hans", target: "ja"),
            LanguagePair(source: "ja", target: "zh-Hans"),
            LanguagePair(source: "zh-Hant", target: "ja"),
            LanguagePair(source: "ja", target: "zh-Hant"),
            LanguagePair(source: "zh-Hans", target: "ko"),
            LanguagePair(source: "ko", target: "zh-Hans"),
        ]
        
        let pair = LanguagePair(source: source.rawValue, target: target.rawValue)
        return commonPairs.contains(pair)
    }
    
    static func supportedLanguagePairs() -> [LanguagePair] {
        return [
            LanguagePair(source: "en", target: "zh-Hans"),
            LanguagePair(source: "zh-Hans", target: "en"),
            LanguagePair(source: "en", target: "zh-Hant"),
            LanguagePair(source: "zh-Hant", target: "en"),
            LanguagePair(source: "en", target: "ja"),
            LanguagePair(source: "ja", target: "en"),
            LanguagePair(source: "en", target: "ko"),
            LanguagePair(source: "ko", target: "en"),
            LanguagePair(source: "en", target: "es"),
            LanguagePair(source: "es", target: "en"),
            LanguagePair(source: "en", target: "fr"),
            LanguagePair(source: "fr", target: "en"),
            LanguagePair(source: "en", target: "de"),
            LanguagePair(source: "de", target: "en"),
            LanguagePair(source: "zh-Hans", target: "ja"),
            LanguagePair(source: "ja", target: "zh-Hans"),
            LanguagePair(source: "zh-Hant", target: "ja"),
            LanguagePair(source: "ja", target: "zh-Hant"),
        ]
    }
}

enum TranslationError: LocalizedError {
    case unsupportedLanguage
    case unsupportedLanguagePair(source: String, target: String)
    case translationNotAvailable
    case platformNotSupported
    case emptyText
    
    var errorDescription: String? {
        switch self {
        case .unsupportedLanguage:
            return "不支持的语言代码"
        case .unsupportedLanguagePair(let source, let target):
            return "不支持的语言对: \(source) -> \(target)"
        case .translationNotAvailable:
            return "翻译功能不可用 (需要 macOS 14+)"
        case .platformNotSupported:
            return "当前平台不支持翻译功能"
        case .emptyText:
            return "文本为空"
        }
    }
}

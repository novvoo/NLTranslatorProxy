import Foundation
import NaturalLanguage
import Translation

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
        let targetLang = NLLanguage(rawValue: normalizedTarget)

        let sourceLang: NLLanguage
        let normalizedSource: String
        
        if let source = sourceLanguage {
            normalizedSource = normalizeLanguageCode(source)
            sourceLang = NLLanguage(rawValue: normalizedSource)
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
        // macOS 26+ 支持 Translation 框架
        if #available(macOS 26.0, *) {
            return try await translateWithTranslationFramework(text: text, from: source, to: target)
        } else {
            // 降级到快捷指令
            return try await translateWithShortcuts(text: text, from: source, to: target)
        }
    }
    
    @available(macOS 26.0, *)
    private func translateWithTranslationFramework(text: String, from source: NLLanguage, to target: NLLanguage) async throws -> String {
        print("🔄 使用 Translation 框架翻译...")
        print("   源语言: \(source.rawValue)")
        print("   目标语言: \(target.rawValue)")
        print("   文本: \(text.prefix(50))...")
        
        let sourceLocale = Locale(identifier: source.rawValue)
        let targetLocale = Locale(identifier: target.rawValue)
        
        let session = TranslationSession(installedSource: sourceLocale.language, target: targetLocale.language)
        
        do {
            // macOS 26 的 translate 方法返回 Response 对象
            let response = try await session.translate(text)
            let translatedText = response.targetText
            
            print("✅ 翻译成功: \(translatedText.prefix(50))...")
            return translatedText
        } catch let error as TranslationError {
            if error.cause == .notInstalled {
                print("⚠️  语言包未安装: \(source.rawValue) -> \(target.rawValue)")
                print("   请在系统设置中下载翻译语言包")
                throw TranslationError.languagePackNotInstalled(source: source.rawValue, target: target.rawValue)
            }
            print("❌ Translation 框架失败: \(error)")
            throw TranslationError.translationNotAvailable
        } catch {
            print("❌ Translation 框架失败: \(error)")
            throw TranslationError.translationNotAvailable
        }
    }
    
    private func translateWithShortcuts(text: String, from source: NLLanguage, to target: NLLanguage) async throws -> String {
        print("🔄 使用快捷指令翻译...")
        print("   源语言: \(source.rawValue)")
        print("   目标语言: \(target.rawValue)")
        print("   文本: \(text.prefix(50))...")
        
        // 创建临时文件存储文本
        let tempDir = FileManager.default.temporaryDirectory
        let inputFile = tempDir.appendingPathComponent("translate_input.txt")
        let outputFile = tempDir.appendingPathComponent("translate_output.txt")
        
        // 写入输入文本
        try text.write(to: inputFile, atomically: true, encoding: .utf8)
        
        // 创建快捷指令脚本
        let shortcutScript = """
        tell application "Shortcuts Events"
            set inputText to read POSIX file "\(inputFile.path)" as «class utf8»
            set translatedText to run shortcut "翻译文本" with input inputText
            
            set outputFile to open for access POSIX file "\(outputFile.path)" with write permission
            set eof of outputFile to 0
            write translatedText to outputFile as «class utf8»
            close access outputFile
        end tell
        """
        
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", shortcutScript]
        
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        
        do {
            try process.run()
            process.waitUntilExit()
            
            if process.terminationStatus == 0 {
                // 读取输出文件
                if let result = try? String(contentsOf: outputFile, encoding: .utf8),
                   !result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    // 清理临时文件
                    try? FileManager.default.removeItem(at: inputFile)
                    try? FileManager.default.removeItem(at: outputFile)
                    
                    print("✅ 翻译成功: \(result.prefix(50))...")
                    return result.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            
            let errorData = pipe.fileHandleForReading.readDataToEndOfFile()
            if let errorMessage = String(data: errorData, encoding: .utf8) {
                print("⚠️  快捷指令错误: \(errorMessage)")
            }
        } catch {
            print("❌ 执行失败: \(error)")
        }
        
        // 清理临时文件
        try? FileManager.default.removeItem(at: inputFile)
        try? FileManager.default.removeItem(at: outputFile)
        
        throw TranslationError.translationNotAvailable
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
    case languagePackNotInstalled(source: String, target: String)
    
    var errorDescription: String? {
        switch self {
        case .unsupportedLanguage:
            return "不支持的语言代码"
        case .unsupportedLanguagePair(let source, let target):
            return "不支持的语言对: \(source) -> \(target)"
        case .translationNotAvailable:
            return "翻译功能不可用 (需要 macOS 26+)"
        case .platformNotSupported:
            return "当前平台不支持翻译功能"
        case .emptyText:
            return "文本为空"
        case .languagePackNotInstalled(let source, let target):
            return "语言包未安装: \(source) -> \(target)。请在系统设置 → 通用 → 语言与地区中下载翻译语言包"
        }
    }
}

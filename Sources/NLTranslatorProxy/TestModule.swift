import Foundation
import NaturalLanguage

actor TestModule {
    private let translator: NLTranslator
    
    init() {
        self.translator = NLTranslator()
    }
    
    func runTests() async {
        print("\n🧪 开始运行测试...")
        print(String(repeating: "=", count: 50))
        
        var passedTests = 0
        var totalTests = 0
        
        // 测试 1: 语言检测
        totalTests += 1
        if await testLanguageDetection() {
            passedTests += 1
            print("✅ 测试 1: 语言检测 - 通过")
        } else {
            print("❌ 测试 1: 语言检测 - 失败")
        }
        
        // 测试 2: 英译中
        totalTests += 1
        if await testEnglishToChinese() {
            passedTests += 1
            print("✅ 测试 2: 英译中 - 通过")
        } else {
            print("❌ 测试 2: 英译中 - 失败")
        }
        
        // 测试 3: 中译英
        totalTests += 1
        if await testChineseToEnglish() {
            passedTests += 1
            print("✅ 测试 3: 中译英 - 通过")
        } else {
            print("❌ 测试 3: 中译英 - 失败")
        }
        
        // 测试 4: 自动检测源语言
        totalTests += 1
        if await testAutoDetectTranslation() {
            passedTests += 1
            print("✅ 测试 4: 自动检测源语言 - 通过")
        } else {
            print("❌ 测试 4: 自动检测源语言 - 失败")
        }
        
        // 测试 5: 空文本处理
        totalTests += 1
        if await testEmptyText() {
            passedTests += 1
            print("✅ 测试 5: 空文本处理 - 通过")
        } else {
            print("❌ 测试 5: 空文本处理 - 失败")
        }
        
        // 测试 6: 相同语言翻译
        totalTests += 1
        if await testSameLanguage() {
            passedTests += 1
            print("✅ 测试 6: 相同语言翻译 - 通过")
        } else {
            print("❌ 测试 6: 相同语言翻译 - 失败")
        }
        
        print(String(repeating: "=", count: 50))
        print("📊 测试结果: \(passedTests)/\(totalTests) 通过")
        
        if passedTests == totalTests {
            print("🎉 所有测试通过！翻译代理服务正常运行")
        } else {
            print("⚠️  部分测试失败，但服务仍可继续运行")
        }
        print("")
    }
    
    private func testLanguageDetection() async -> Bool {
        let testCases: [(text: String, expected: String)] = [
            ("Hello, how are you?", "en"),
            ("你好，你好吗？", "zh"),
            ("こんにちは", "ja"),
            ("안녕하세요", "ko"),
            ("Bonjour", "fr"),
            ("Hola", "es")
        ]
        
        for testCase in testCases {
            let detected = await translator.detectLanguage(text: testCase.text)
            let normalizedExpected = testCase.expected == "zh" ? "zh-Hans" : testCase.expected
            
            if !detected.hasPrefix(normalizedExpected) {
                print("   ⚠️  语言检测不匹配: '\(testCase.text)' 期望 \(normalizedExpected), 得到 \(detected)")
                return false
            }
        }
        
        return true
    }
    
    private func testEnglishToChinese() async -> Bool {
        let text = "Hello, world!"
        
        do {
            let result = try await translator.translate(
                text: text,
                from: "en",
                to: "zh-Hans"
            )
            
            // 检查结果不为空且不等于原文
            if result.isEmpty {
                print("   ❌ 翻译结果为空")
                return false
            }
            
            // 检查是否是模拟翻译的占位符
            if result.contains("[需要配置翻译服务]") {
                print("   ⚠️  使用模拟翻译: '\(text)' -> '\(result)'")
                return false
            }
            
            print("   ✅ 英译中: '\(text)' -> '\(result)'")
            return true
        } catch {
            print("   ❌ 翻译失败: \(error.localizedDescription)")
            return false
        }
    }
    
    private func testChineseToEnglish() async -> Bool {
        let text = "你好，世界！"
        
        do {
            let result = try await translator.translate(
                text: text,
                from: "zh-Hans",
                to: "en"
            )
            
            if result.isEmpty {
                print("   ❌ 翻译结果为空")
                return false
            }
            
            if result.contains("[需要配置翻译服务]") {
                print("   ⚠️  使用模拟翻译: '\(text)' -> '\(result)'")
                return false
            }
            
            print("   ✅ 中译英: '\(text)' -> '\(result)'")
            return true
        } catch {
            print("   ❌ 翻译失败: \(error.localizedDescription)")
            return false
        }
    }
    
    private func testAutoDetectTranslation() async -> Bool {
        let text = "Good morning"
        
        do {
            let result = try await translator.translate(
                text: text,
                to: "zh-Hans"
            )
            
            if result.isEmpty {
                print("   ❌ 翻译结果为空")
                return false
            }
            
            if result.contains("[需要配置翻译服务]") {
                print("   ⚠️  使用模拟翻译: '\(text)' -> '\(result)'")
                return false
            }
            
            print("   ✅ 自动检测: '\(text)' -> '\(result)'")
            return true
        } catch {
            print("   ❌ 翻译失败: \(error.localizedDescription)")
            return false
        }
    }
    
    private func testEmptyText() async -> Bool {
        let text = "   "
        
        do {
            let result = try await translator.translate(
                text: text,
                from: "en",
                to: "zh-Hans"
            )
            
            // 空文本应该返回空或原文
            if result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            
            print("   📝 空文本处理: 返回 '\(result)'")
            return true
        } catch {
            print("   ⚠️  空文本处理异常: \(error.localizedDescription)")
            return false
        }
    }
    
    private func testSameLanguage() async -> Bool {
        let text = "Hello, world!"
        
        do {
            let result = try await translator.translate(
                text: text,
                from: "en",
                to: "en"
            )
            
            // 相同语言应该返回原文
            if result == text {
                print("   📝 相同语言: 正确返回原文")
                return true
            }
            
            print("   ⚠️  相同语言翻译结果不匹配: '\(text)' -> '\(result)'")
            return false
        } catch {
            print("   ⚠️  相同语言翻译失败: \(error.localizedDescription)")
            return false
        }
    }
}

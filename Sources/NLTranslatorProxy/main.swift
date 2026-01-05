import Foundation
import NaturalLanguage

// 运行测试模块
let testModule = TestModule()
await testModule.runTests()

// 启动翻译服务器
let server = TranslationServer()
await server.start()

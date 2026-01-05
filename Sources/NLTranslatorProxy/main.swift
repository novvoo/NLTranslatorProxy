import Foundation
import NaturalLanguage

@main
struct NLTranslatorProxy {
    static func main() async {
        let server = TranslationServer()
        await server.start()
    }
}

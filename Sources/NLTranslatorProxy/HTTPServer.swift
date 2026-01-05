import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct HTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data?
}

struct HTTPResponse {
    let statusCode: Int
    let headers: [String: String]
    let body: Data
    
    init(statusCode: Int, headers: [String: String] = [:], body: [String: Any]) {
        self.statusCode = statusCode
        var allHeaders = headers
        allHeaders["Content-Type"] = "application/json"
        self.headers = allHeaders
        self.body = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }
    
    init(statusCode: Int, headers: [String: String] = [:], body: Data) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }
}

class HTTPServer {
    private let port: Int
    private let handler: (HTTPRequest) async -> HTTPResponse
    
    init(port: Int, handler: @escaping (HTTPRequest) async -> HTTPResponse) {
        self.port = port
        self.handler = handler
    }
    
    func run() async throws {
        let serverSocket = socket(AF_INET, SOCK_STREAM, 0)
        guard serverSocket >= 0 else {
            throw ServerError.socketCreationFailed
        }
        
        var reuseAddr = 1
        setsockopt(serverSocket, SOL_SOCKET, SO_REUSEADDR, &reuseAddr, socklen_t(MemoryLayout<Int>.size))
        
        var serverAddress = sockaddr_in()
        serverAddress.sin_family = sa_family_t(AF_INET)
        serverAddress.sin_port = in_port_t(port).bigEndian
        serverAddress.sin_addr.s_addr = INADDR_ANY.bigEndian
        
        let bindResult = withUnsafePointer(to: &serverAddress) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverSocket, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        
        guard bindResult >= 0 else {
            close(serverSocket)
            throw ServerError.bindFailed
        }
        
        guard listen(serverSocket, 5) >= 0 else {
            close(serverSocket)
            throw ServerError.listenFailed
        }
        
        print("✅ 服务器监听端口 \(port)")
        print("🔗 测试命令: curl http://localhost:\(port)/health")
        
        while true {
            var clientAddress = sockaddr_in()
            var clientAddressLength = socklen_t(MemoryLayout<sockaddr_in>.size)
            
            let clientSocket = withUnsafeMutablePointer(to: &clientAddress) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    accept(serverSocket, $0, &clientAddressLength)
                }
            }
            
            guard clientSocket >= 0 else {
                continue
            }
            
            Task {
                await self.handleClient(socket: clientSocket)
            }
        }
    }
    
    private func handleClient(socket: Int32) async {
        defer { close(socket) }
        
        // 读取请求
        var buffer = [UInt8](repeating: 0, count: 8192)
        let bytesRead = recv(socket, &buffer, buffer.count, 0)
        
        guard bytesRead > 0 else {
            print("⚠️  没有读取到数据")
            return
        }
        
        let requestData = Data(buffer[..<bytesRead])
        guard let requestString = String(data: requestData, encoding: .utf8) else {
            print("⚠️  无法解析请求为 UTF-8")
            return
        }
        
        print("📥 收到请求:\n\(requestString.prefix(200))...")
        
        // 解析请求
        guard let request = parseRequest(requestString) else {
            print("⚠️  请求解析失败")
            let response = HTTPResponse(statusCode: 400, body: ["error": "Bad Request"])
            sendResponse(response, to: socket)
            return
        }
        
        print("✅ 请求解析成功: \(request.method) \(request.path)")
        if let body = request.body, let bodyStr = String(data: body, encoding: .utf8) {
            print("📦 请求体: \(bodyStr)")
        }
        
        // 处理请求
        let response = await handler(request)
        print("📤 发送响应: \(response.statusCode)")
        sendResponse(response, to: socket)
    }
    
    private func parseRequest(_ requestString: String) -> HTTPRequest? {
        // 分割请求头和请求体
        guard let headerBodySeparator = requestString.range(of: "\r\n\r\n") else {
            print("⚠️  未找到请求头和请求体分隔符")
            return nil
        }
        
        let headerPart = String(requestString[..<headerBodySeparator.lowerBound])
        let bodyPart = String(requestString[headerBodySeparator.upperBound...])
        
        let lines = headerPart.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        
        let components = requestLine.components(separatedBy: " ")
        guard components.count >= 2 else { return nil }
        
        let method = components[0]
        let path = components[1]
        
        var headers: [String: String] = [:]
        
        for line in lines.dropFirst() {
            if let colonIndex = line.firstIndex(of: ":") {
                let key = String(line[..<colonIndex]).trimmingCharacters(in: .whitespaces)
                let value = String(line[line.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }
        
        let body = bodyPart.isEmpty ? nil : bodyPart.data(using: .utf8)
        
        return HTTPRequest(method: method, path: path, headers: headers, body: body)
    }
    
    private func sendResponse(_ response: HTTPResponse, to socket: Int32) {
        var responseString = "HTTP/1.1 \(response.statusCode) \(statusText(for: response.statusCode))\r\n"
        
        for (key, value) in response.headers {
            responseString += "\(key): \(value)\r\n"
        }
        
        responseString += "Content-Length: \(response.body.count)\r\n"
        responseString += "Connection: close\r\n"
        responseString += "\r\n"
        
        if let headerData = responseString.data(using: .utf8) {
            _ = headerData.withUnsafeBytes { bytes in
                send(socket, bytes.baseAddress, headerData.count, 0)
            }
        }
        
        _ = response.body.withUnsafeBytes { bytes in
            send(socket, bytes.baseAddress, response.body.count, 0)
        }
    }
    
    private func statusText(for code: Int) -> String {
        switch code {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 404: return "Not Found"
        case 500: return "Internal Server Error"
        default: return "Unknown"
        }
    }
}

enum ServerError: Error {
    case socketCreationFailed
    case bindFailed
    case listenFailed
}


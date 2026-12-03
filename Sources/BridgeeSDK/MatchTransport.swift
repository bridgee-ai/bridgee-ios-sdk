import Foundation

/// Nunca encaminhar o header de tenant por redirect.
internal class MatchRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

internal enum MatchTransport {
    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        return configuration
    }
    static func send(_ request: URLRequest, completion: @escaping (Result<APIResponse, Error>) -> Void) {
        BoundedMatchOperation(completion: completion).start(request)
    }
}

/// Delegate serial do URLSession: limita o corpo antes de acumular a resposta.
internal final class BoundedMatchOperation: MatchRedirectPolicy, URLSessionDataDelegate {
    private var completion: ((Result<APIResponse, Error>) -> Void)?
    private var buffer = Data()
    private var ownedSession: URLSession?
    init(completion: @escaping (Result<APIResponse, Error>) -> Void) { self.completion = completion; super.init() }
    func start(_ request: URLRequest) {
        let session = URLSession(configuration: MatchTransport.configuration(), delegate: self, delegateQueue: nil)
        ownedSession = session
        session.dataTask(with: request).resume()
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let response = response as? HTTPURLResponse else {
            completionHandler(.cancel); finish(.failure(APIError.networkError(URLError(.badServerResponse)))); return
        }
        guard response.statusCode == 200 else {
            completionHandler(.cancel)
            finish(.failure(response.statusCode == 404 ? APIError.notFound : APIError.serverError(statusCode: response.statusCode))); return
        }
        guard response.expectedContentLength <= 16384 else {
            completionHandler(.cancel); finish(.failure(APIError.networkError(URLError(.dataLengthExceedsMaximum)))); return
        }
        completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard completion != nil else { return }
        guard data.count <= 16384 - buffer.count else {
            dataTask.cancel(); finish(.failure(APIError.networkError(URLError(.dataLengthExceedsMaximum)))); return
        }
        buffer.append(data)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard completion != nil else { return }
        if let error = error { finish(.failure(APIError.networkError(error))); return }
        do { finish(.success(try JSONDecoder().decode(APIResponse.self, from: buffer))) }
        catch { finish(.failure(APIError.decodingError(error))) }
    }
    private func finish(_ result: Result<APIResponse, Error>) {
        guard let callback = completion else { return }
        completion = nil; buffer.removeAll(keepingCapacity: false)
        ownedSession?.invalidateAndCancel(); ownedSession = nil
        callback(result)
    }
}

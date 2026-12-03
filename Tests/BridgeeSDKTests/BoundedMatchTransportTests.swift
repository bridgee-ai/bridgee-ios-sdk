import XCTest
@testable import BridgeeSDK

final class BoundedMatchTransportTests: XCTestCase {
    private let url = URL(string: "https://example.invalid/match")!
    func testTimeoutsBoundTheResourceAndIdleRequest() {
        let configuration = MatchTransport.configuration()
        XCTAssertEqual(configuration.timeoutIntervalForRequest, 12)
        XCTAssertEqual(configuration.timeoutIntervalForResource, 20)
    }
    func testValidBodyCompletesOnceWithoutResumingNetworkTask() throws {
        let session = URLSession(configuration: .ephemeral); defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: url); defer { task.cancel() }
        var calls = 0
        let operation = BoundedMatchOperation { result in calls += 1; XCTAssertEqual(try? result.get().utm_campaign, "campaign") }
        operation.urlSession(session, dataTask: task, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!) { XCTAssertEqual($0, .allow) }
        operation.urlSession(session, dataTask: task, didReceive: try JSONEncoder().encode(APIResponse(utm_source: "source", utm_medium: "cpc", utm_campaign: "campaign")))
        operation.urlSession(session, task: task, didCompleteWithError: nil)
        operation.urlSession(session, task: task, didCompleteWithError: URLError(.cancelled))
        XCTAssertEqual(calls, 1)
    }
    func testLargeDeclaredOrStreamedBodiesFailBeforeDecoding() {
        let session = URLSession(configuration: .ephemeral); defer { session.invalidateAndCancel() }
        for declared in [true, false] {
            let task = session.dataTask(with: url); defer { task.cancel() }
            var calls = 0
            let operation = BoundedMatchOperation { result in calls += 1; if case .success = result { XCTFail("Oversized response cannot be accepted") } }
            let headers = declared ? ["Content-Length": "16385"] : [:]
            operation.urlSession(session, dataTask: task, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!) { XCTAssertEqual($0, declared ? .cancel : .allow) }
            if !declared {
                operation.urlSession(session, dataTask: task, didReceive: Data(repeating: 32, count: 16384))
                operation.urlSession(session, dataTask: task, didReceive: Data([32]))
            }
            operation.urlSession(session, task: task, didCompleteWithError: URLError(.cancelled))
            XCTAssertEqual(calls, 1)
        }
    }
    func testErrorStatusDoesNotConsumeBodyOrAcceptRedirects() {
        let session = URLSession(configuration: .ephemeral); defer { session.invalidateAndCancel() }
        for status in [204, 302, 401, 402, 404, 409, 503] {
            let task = session.dataTask(with: url); defer { task.cancel() }; var calls = 0
            let operation = BoundedMatchOperation { result in
                calls += 1
                if case .failure(let error) = result {
                    if status != 404 { XCTAssertEqual(error.localizedDescription, "match_http_error:\(status)") }
                } else { XCTFail("Error status cannot be accepted") }
            }
            operation.urlSession(session, dataTask: task, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!) { XCTAssertEqual($0, .cancel) }
            operation.urlSession(session, dataTask: task, didReceive: Data("private-server-error".utf8))
            operation.urlSession(session, task: task, didCompleteWithError: nil)
            XCTAssertEqual(calls, 1)
        }
    }
    func testNetworkDescriptionsCannotEchoExternalDetails() {
        let external = NSError(domain: "synthetic", code: 1, userInfo: [NSLocalizedDescriptionKey: "private-key-and-path"])
        XCTAssertFalse(APIError.networkError(external).localizedDescription.contains("private-"))
        XCTAssertFalse(APIError.networkError(URLError(.unknown, userInfo: [NSLocalizedDescriptionKey: "private-key"])).localizedDescription.contains("private-"))
    }
}

@testable import HotwireNative
import WebKit
import XCTest

class ScriptMessageHandlerTests: XCTestCase, ScriptMessageHandlerDelegate {
    private let mainFrameMessage = XCTestExpectation(description: "Receive the main frame message.")

    @MainActor
    func test_ignoresMessagesFromChildFrames() {
        let webView = WKWebView()
        let handler = ScriptMessageHandler(delegate: self)
        webView.configuration.userContentController.add(handler, name: "test")

        let html = """
        <script>
            window.onmessage = () => window.webkit.messageHandlers.test.postMessage("main")
        </script>
        <iframe srcdoc="<script>
            window.webkit.messageHandlers.test.postMessage('child')
            parent.postMessage('done', '*')
        </script>"></iframe>
        """
        webView.loadHTMLString(html, baseURL: URL(string: "https://turbo.test"))

        withExtendedLifetime(webView) {
            wait(for: [mainFrameMessage], timeout: 5)
        }
    }

    func scriptMessageHandlerDidReceiveMessage(_ scriptMessage: WKScriptMessage) {
        XCTAssertTrue(scriptMessage.frameInfo.isMainFrame)
        XCTAssertEqual(scriptMessage.body as? String, "main")
        mainFrameMessage.fulfill()
    }
}

import XCTest
@testable import AirshipFrameworkProxy

class ProxyPushPayloadTests: XCTestCase {

    func testParsesSubtitle() throws {
        let payload = try ProxyPushPayload(userInfo: [
            "aps": [
                "alert": [
                    "title": "Title",
                    "subtitle": "Subtitle",
                    "body": "Body"
                ]
            ]
        ])

        XCTAssertEqual("Title", payload.title)
        XCTAssertEqual("Subtitle", payload.subtitle)
        XCTAssertEqual("Body", payload.alert)
    }

    func testNoSubtitle() throws {
        let payload = try ProxyPushPayload(userInfo: ["aps": ["alert": "Body"]])
        XCTAssertNil(payload.subtitle)

        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(payload)) as? [String: Any]
        XCTAssertNil(json?["subtitle"])
    }
}

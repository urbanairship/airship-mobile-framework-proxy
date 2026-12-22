/* Copyright Airship and Contributors */

import XCTest
import AirshipCore
@testable import AirshipAutomation
@testable import AirshipFrameworkProxy

@MainActor
final class InAppMessageDisplayedEventTest: XCTestCase {

    private let emitter = AirshipProxyEventEmitter()

    func testBody() throws {
        let event = InAppMessageDisplayedProxyEvent(
            displayed(
                scheduleID: "schedule",
                extras: try AirshipJSON.wrap(["key": "value"]),
                campaigns: try AirshipJSON.wrap(["categories": ["promo"]])
            )
        )

        XCTAssertEqual(event.type, .inAppMessageDisplayed)
        XCTAssertEqual(
            try AirshipJSON.wrap(event.body),
            try AirshipJSON.wrap([
                "scheduleId": "schedule",
                "extras": ["key": "value"],
                "campaigns": ["categories": ["promo"]]
            ])
        )
    }

    func testBodyOmitsMissingExtrasAndCampaigns() throws {
        let event = InAppMessageDisplayedProxyEvent(displayed(scheduleID: "schedule"))

        XCTAssertEqual(
            try AirshipJSON.wrap(event.body),
            try AirshipJSON.wrap(["scheduleId": "schedule"])
        )
    }

    func testForwardsEveryEventInOrder() async throws {
        let (stream, continuation) = AsyncStream<InAppMessageDisplayedEvent>.makeStream()
        continuation.yield(displayed(scheduleID: "first"))
        continuation.yield(displayed(scheduleID: "second"))
        continuation.yield(displayed(scheduleID: "first"))
        continuation.finish()

        await AirshipInAppProxy.forwardDisplayedEvents(stream, to: emitter)

        let taken = emitter.takePendingEvents(type: .inAppMessageDisplayed)
        let ids = try taken.map { event -> String in
            let body = try AirshipJSON.wrap(event.body)
            return try XCTUnwrap(body.object?["scheduleId"]?.string)
        }
        XCTAssertEqual(ids, ["first", "second", "first"])
    }

    func testNothingForwardedFromEmptyStream() async {
        let (stream, continuation) = AsyncStream<InAppMessageDisplayedEvent>.makeStream()
        continuation.finish()

        await AirshipInAppProxy.forwardDisplayedEvents(stream, to: emitter)

        XCTAssertFalse(emitter.hasAnyEvents())
    }

    private func displayed(
        scheduleID: String,
        extras: AirshipJSON? = nil,
        campaigns: AirshipJSON? = nil
    ) -> InAppMessageDisplayedEvent {
        InAppMessageDisplayedEvent(
            scheduleID: scheduleID,
            message: InAppMessage(
                name: "message",
                displayContent: .custom(.string("content")),
                extras: extras
            ),
            campaigns: campaigns
        )
    }
}

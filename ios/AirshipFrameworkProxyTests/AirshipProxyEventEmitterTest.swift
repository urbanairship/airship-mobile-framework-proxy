import XCTest
import AirshipCore
@testable import AirshipFrameworkProxy

@MainActor
final class AirshipProxyEventEmitterTest: XCTestCase {

    private let emitter = AirshipProxyEventEmitter()


    func testProcessPendingOrder() async {
        emitter.addEvent(TestEvent(type: .channelCreated))
        emitter.addEvent(TestEvent(type: .deepLinkReceived))
        emitter.addEvent(TestEvent(type: .channelCreated))

        var hasEvents = emitter.hasAnyEvents()
        XCTAssertTrue(hasEvents)

        var order: [AirshipProxyEventType] = []
        emitter.processPendingEvents(type: nil) { event in
            order.append(event.type)
            return true
        }

        XCTAssertEqual(order, [.channelCreated, .deepLinkReceived, .channelCreated])

        hasEvents = emitter.hasAnyEvents()
        XCTAssertFalse(hasEvents)
    }

    func testDisplayedEventsAreNotReplaced() {
        emitter.addEvent(TestEvent(type: .inAppMessageDisplayed))
        emitter.addEvent(TestEvent(type: .inAppMessageDisplayed))

        XCTAssertEqual(emitter.takePendingEvents(type: .inAppMessageDisplayed).count, 2)
    }

    func testDisplayedEventsDropOldestPastLimit() {
        for index in 0..<70 {
            emitter.addEvent(TestEvent(type: .inAppMessageDisplayed, body: .number(Double(index))))
        }
        emitter.addEvent(TestEvent(type: .channelCreated))

        let taken = emitter.takePendingEvents(type: .inAppMessageDisplayed)
        XCTAssertEqual(taken.count, 64)
        XCTAssertEqual((taken.first as? TestEvent)?.body, .number(6))
        XCTAssertEqual((taken.last as? TestEvent)?.body, .number(69))
        XCTAssertTrue(emitter.hasEvent(type: .channelCreated))
    }

    func testDisplayedEventsAtLimitAreKept() {
        for index in 0..<64 {
            emitter.addEvent(TestEvent(type: .inAppMessageDisplayed, body: .number(Double(index))))
        }

        let taken = emitter.takePendingEvents(type: .inAppMessageDisplayed)
        XCTAssertEqual(taken.count, 64)
        XCTAssertEqual((taken.first as? TestEvent)?.body, .number(0))
    }

    func testDisplayedLimitDoesNotAffectOtherEvents() {
        emitter.addEvent(TestEvent(type: .channelCreated, body: .number(0)))
        for _ in 0..<70 {
            emitter.addEvent(TestEvent(type: .inAppMessageDisplayed))
        }
        emitter.addEvent(TestEvent(type: .channelCreated, body: .number(1)))
        for _ in 0..<70 {
            emitter.addEvent(TestEvent(type: .inAppMessageDisplayed))
        }

        let channel = emitter.takePendingEvents(type: .channelCreated)
        XCTAssertEqual(channel.compactMap { ($0 as? TestEvent)?.body }, [.number(0), .number(1)])
    }

    func testReplacePendingStillReplacesOtherTypes() {
        emitter.addEvent(TestEvent(type: .inAppMessageDisplayed))
        emitter.addEvent(TestEvent(type: .featureFlagStatusChanged), replacePending: true)
        emitter.addEvent(TestEvent(type: .featureFlagStatusChanged), replacePending: true)

        XCTAssertEqual(emitter.takePendingEvents(type: .featureFlagStatusChanged).count, 1)
        XCTAssertEqual(emitter.takePendingEvents(type: .inAppMessageDisplayed).count, 1)
    }
}

fileprivate struct TestEvent: AirshipProxyEvent {
    typealias T = AirshipJSON

    var type: AirshipProxyEventType
    var body: AirshipJSON  = .bool(true)
}


/* Copyright Airship and Contributors */

package com.urbanairship.android.framework.proxy

import com.urbanairship.android.framework.proxy.events.Event
import com.urbanairship.android.framework.proxy.events.EventEmitter
import com.urbanairship.android.framework.proxy.events.EventType
import com.urbanairship.json.JsonMap
import com.urbanairship.json.jsonMapOf
import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
public class EventEmitterTest {

    private val emitter = EventEmitter()

    @Test
    public fun testProcessPendingOrder() {
        emitter.addEvent(TestEvent(EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED))
        emitter.addEvent(TestEvent(EventType.FOREGROUND_NOTIFICATION_RESPONSE_RECEIVED))
        emitter.addEvent(TestEvent(EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED))

        assert(emitter.hasEvents(EventType.values().toList()))

        var order = mutableListOf<EventType>()
        emitter.processPending(EventType.values().toList()) {
            order.add(it.type)
        }

        assert(
            order == listOf(
                EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED,
                EventType.FOREGROUND_NOTIFICATION_RESPONSE_RECEIVED,
                EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED
            )
        )

        assert(!emitter.hasEvents(EventType.values().toList()))
    }

    @Test
    public fun testTakePendingFiltersByType() {
        emitter.addEvent(TestEvent(EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED))
        emitter.addEvent(TestEvent(EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED))
        emitter.addEvent(TestEvent(EventType.FOREGROUND_NOTIFICATION_RESPONSE_RECEIVED))
        emitter.addEvent(TestEvent(EventType.CHANNEL_CREATED))

        assertTrue(emitter.takePending(emptyList()).isEmpty())
        assertEquals(2, emitter.takePending(listOf(EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED)).size)
        assertEquals(0, emitter.takePending(listOf(EventType.BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED)).size)
        assertEquals(1, emitter.takePending(listOf(EventType.FOREGROUND_NOTIFICATION_RESPONSE_RECEIVED)).size)
        assertEquals(1, emitter.takePending(listOf(EventType.CHANNEL_CREATED)).size)
    }

    @Test
    public fun testDisplayedEventsAreNotReplaced() {
        emitter.addEvent(TestEvent(EventType.IN_APP_MESSAGE_DISPLAYED))
        emitter.addEvent(TestEvent(EventType.IN_APP_MESSAGE_DISPLAYED))

        assertEquals(2, emitter.takePending(listOf(EventType.IN_APP_MESSAGE_DISPLAYED)).size)
    }

    @Test
    public fun testDisplayedEventsDropOldestPastLimit() {
        repeat(70) {
            emitter.addEvent(TestEvent(EventType.IN_APP_MESSAGE_DISPLAYED, jsonMapOf("index" to it)))
        }
        emitter.addEvent(TestEvent(EventType.CHANNEL_CREATED))

        val taken = emitter.takePending(listOf(EventType.IN_APP_MESSAGE_DISPLAYED))
        assertEquals(64, taken.size)
        assertEquals(6, taken.first().body.require("index").getInt(-1))
        assertEquals(69, taken.last().body.require("index").getInt(-1))
        assertTrue(emitter.hasEvents(listOf(EventType.CHANNEL_CREATED)))
    }

    @Test
    public fun testDisplayedEventsAtLimitAreKept() {
        repeat(64) {
            emitter.addEvent(TestEvent(EventType.IN_APP_MESSAGE_DISPLAYED, jsonMapOf("index" to it)))
        }

        val taken = emitter.takePending(listOf(EventType.IN_APP_MESSAGE_DISPLAYED))
        assertEquals(64, taken.size)
        assertEquals(0, taken.first().body.require("index").getInt(-1))
    }

    @Test
    public fun testDisplayedLimitDoesNotAffectOtherEvents() {
        emitter.addEvent(TestEvent(EventType.CHANNEL_CREATED, jsonMapOf("index" to 0)))
        repeat(70) {
            emitter.addEvent(TestEvent(EventType.IN_APP_MESSAGE_DISPLAYED))
        }
        emitter.addEvent(TestEvent(EventType.CHANNEL_CREATED, jsonMapOf("index" to 1)))
        repeat(70) {
            emitter.addEvent(TestEvent(EventType.IN_APP_MESSAGE_DISPLAYED))
        }

        val channel = emitter.takePending(listOf(EventType.CHANNEL_CREATED))
        assertEquals(listOf(0, 1), channel.map { it.body.require("index").getInt(-1) })
    }

    @Test
    public fun testReplacePendingStillReplacesOtherTypes() {
        emitter.addEvent(TestEvent(EventType.IN_APP_MESSAGE_DISPLAYED))
        emitter.addEvent(TestEvent(EventType.FEATURE_FLAG_STATUS_CHANGED), replacePending = true)
        emitter.addEvent(TestEvent(EventType.FEATURE_FLAG_STATUS_CHANGED), replacePending = true)

        assertEquals(1, emitter.takePending(listOf(EventType.FEATURE_FLAG_STATUS_CHANGED)).size)
        assertEquals(1, emitter.takePending(listOf(EventType.IN_APP_MESSAGE_DISPLAYED)).size)
    }
}

public class TestEvent(override val type: EventType, override val body: JsonMap = JsonMap.EMPTY_MAP) : Event

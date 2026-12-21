/* Copyright Airship and Contributors */

package com.urbanairship.android.framework.proxy

import com.urbanairship.android.framework.proxy.events.EventEmitter
import com.urbanairship.android.framework.proxy.events.EventType
import com.urbanairship.android.framework.proxy.events.MessageDisplayedEvent
import com.urbanairship.android.framework.proxy.events.forwardTo
import com.urbanairship.iam.InAppMessageDisplayedEvent
import com.urbanairship.json.JsonMap
import com.urbanairship.json.JsonValue
import com.urbanairship.json.jsonMapOf
import io.mockk.every
import io.mockk.mockk
import junit.framework.TestCase.assertEquals
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
public class MessageDisplayedEventTest {

    @Test
    public fun testBody() {
        val event = MessageDisplayedEvent(
            displayed(
                scheduleId = "schedule",
                extras = jsonMapOf("key" to "value"),
                campaigns = jsonMapOf("categories" to listOf("promo")).toJsonValue()
            )
        )

        assertEquals(EventType.IN_APP_MESSAGE_DISPLAYED, event.type)
        assertEquals(
            jsonMapOf(
                "scheduleId" to "schedule",
                "extras" to jsonMapOf("key" to "value"),
                "campaigns" to jsonMapOf("categories" to listOf("promo"))
            ),
            event.body
        )
    }

    @Test
    public fun testBodyWithoutExtrasOrCampaigns() {
        val body = MessageDisplayedEvent(displayed("schedule")).body

        assertEquals(setOf("scheduleId"), body.keySet())
    }

    @Test
    public fun testForwardsEveryEmissionInOrder() {
        val flow = MutableSharedFlow<InAppMessageDisplayedEvent>()
        val emitter = EventEmitter()

        runTest(UnconfinedTestDispatcher()) {
            val job = launch { flow.forwardTo(emitter) }
            flow.emit(displayed("first"))
            flow.emit(displayed("second"))
            flow.emit(displayed("first"))
            job.cancel()
        }

        val taken = emitter.takePending(listOf(EventType.IN_APP_MESSAGE_DISPLAYED))
        assertEquals(
            listOf("first", "second", "first"),
            taken.map { it.body.require("scheduleId").requireString() }
        )
    }

    @Test
    public fun testNothingForwardedBeforeFirstEmission() {
        val flow = MutableSharedFlow<InAppMessageDisplayedEvent>()
        val emitter = EventEmitter()

        runTest(UnconfinedTestDispatcher()) {
            val job = launch { flow.forwardTo(emitter) }
            job.cancel()
        }

        assertEquals(0, emitter.takePending(listOf(EventType.IN_APP_MESSAGE_DISPLAYED)).size)
    }

    private fun displayed(
        scheduleId: String,
        extras: JsonMap? = null,
        campaigns: JsonValue? = null
    ): InAppMessageDisplayedEvent = mockk {
        every { this@mockk.scheduleId } returns scheduleId
        every { message } returns mockk { every { this@mockk.extras } returns extras }
        every { this@mockk.campaigns } returns campaigns
    }
}

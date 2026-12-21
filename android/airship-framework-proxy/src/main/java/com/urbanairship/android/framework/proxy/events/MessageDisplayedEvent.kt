/* Copyright Airship and Contributors */

package com.urbanairship.android.framework.proxy.events

import com.urbanairship.iam.InAppMessageDisplayedEvent
import com.urbanairship.json.JsonMap
import com.urbanairship.json.jsonMapOf
import kotlinx.coroutines.flow.Flow

/**
 * Emitted each time an in-app message or Scene becomes visible.
 *
 * @param event The native displayed event.
 */
internal class MessageDisplayedEvent(event: InAppMessageDisplayedEvent) : Event {
    override val type = EventType.IN_APP_MESSAGE_DISPLAYED

    override val body: JsonMap = jsonMapOf(
        "scheduleId" to event.scheduleId,
        "extras" to event.message.extras,
        "campaigns" to event.campaigns
    )
}

/**
 * Adds a [MessageDisplayedEvent] to the emitter for each element, until the flow completes.
 *
 * @param emitter The emitter to add events to.
 */
internal suspend fun Flow<InAppMessageDisplayedEvent>.forwardTo(emitter: EventEmitter) {
    collect { emitter.addEvent(MessageDisplayedEvent(it)) }
}

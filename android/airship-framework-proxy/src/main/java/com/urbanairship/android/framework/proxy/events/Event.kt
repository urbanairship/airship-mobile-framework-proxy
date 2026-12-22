/* Copyright Airship and Contributors */

package com.urbanairship.android.framework.proxy.events

import com.urbanairship.json.JsonMap

public enum class EventType {
    CHANNEL_CREATED,
    DEEP_LINK_RECEIVED,
    DISPLAY_MESSAGE_CENTER,
    DISPLAY_PREFERENCE_CENTER,
    MESSAGE_CENTER_UPDATED,
    PUSH_TOKEN_RECEIVED,
    FOREGROUND_NOTIFICATION_RESPONSE_RECEIVED,
    BACKGROUND_NOTIFICATION_RESPONSE_RECEIVED,
    FOREGROUND_PUSH_RECEIVED,
    BACKGROUND_PUSH_RECEIVED,
    NOTIFICATION_STATUS_CHANGED,
    PENDING_EMBEDDED_UPDATED,
    OVERRIDE_FOREGROUND_PRESENTATION,
    FEATURE_FLAG_STATUS_CHANGED,
    IN_APP_MESSAGE_DISPLAYED
}

/**
 * Event interface.
 */
public interface Event {

    /**
     * The event name.
     */
    public val type: EventType

    /**
     * The event body.
     */
    public val body: JsonMap
}

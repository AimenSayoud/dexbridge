package com.aymen.dexbridge.android.service

import android.app.Notification
import android.app.RemoteInput
import android.content.Intent
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import com.aymen.dexbridge.android.DexBridgeCompanionApp
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.concurrent.ConcurrentHashMap

class DexNotificationListener : NotificationListenerService() {

    companion object {
        private val _recentNotifications = MutableStateFlow<List<BridgeMessage.NotificationEvent>>(emptyList())
        val recentNotifications: StateFlow<List<BridgeMessage.NotificationEvent>> = _recentNotifications.asStateFlow()
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val replyActions = ConcurrentHashMap<String, Notification.Action>()

    override fun onListenerConnected() {
        super.onListenerConnected()
        val app = application as DexBridgeCompanionApp
        scope.launch {
            app.bridgeClient.incomingMessages.collect { msg ->
                if (msg is BridgeMessage.NotificationAction) {
                    handleMacAction(msg)
                }
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        sbn ?: return
        if (sbn.packageName == packageName || sbn.isOngoing) return

        val extras = sbn.notification.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
        if (title.isBlank() && text.isBlank()) return

        val appLabel = runCatching {
            val ai = packageManager.getApplicationInfo(sbn.packageName, 0)
            packageManager.getApplicationLabel(ai).toString()
        }.getOrDefault(sbn.packageName)

        if (sbn.notification.category == Notification.CATEGORY_TRANSPORT) {
            (application as DexBridgeCompanionApp).bridgeClient.send(
                BridgeMessage.NowPlaying(
                    title = title,
                    artist = text,
                    source = appLabel,
                    isPlaying = true
                )
            )
            return
        }

        val replyAction = findReplyAction(sbn.notification)
        if (replyAction != null) {
            replyActions[sbn.key] = replyAction
        }

        val event = BridgeMessage.NotificationEvent(
            key = sbn.key,
            packageName = sbn.packageName,
            appName = appLabel,
            title = title,
            text = text,
            canReply = replyAction != null,
            otpCode = extractOtp("$title $text"),
            timestampMs = sbn.postTime
        )

        _recentNotifications.value = (listOf(event) + _recentNotifications.value).take(25)
        (application as DexBridgeCompanionApp).bridgeClient.send(event)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        sbn?.let { replyActions.remove(it.key) }
    }

    private fun handleMacAction(action: BridgeMessage.NotificationAction) {
        when (action.action) {
            BridgeMessage.NotificationAction.ActionType.DISMISS -> {
                runCatching { cancelNotification(action.key) }
            }
            BridgeMessage.NotificationAction.ActionType.REPLY -> {
                val replyText = action.replyText ?: return
                val notifAction = replyActions[action.key] ?: return
                val remoteInputs = notifAction.remoteInputs ?: return
                val bundle = Bundle()
                for (input in remoteInputs) {
                    bundle.putCharSequence(input.resultKey, replyText)
                }
                val replyIntent = Intent().apply {
                    RemoteInput.addResultsToIntent(remoteInputs, this, bundle)
                }
                runCatching { notifAction.actionIntent.send(this, 0, replyIntent) }
            }
        }
    }

    private fun findReplyAction(notification: Notification): Notification.Action? =
        notification.actions?.firstOrNull { action ->
            action.remoteInputs?.isNotEmpty() == true
        }

    private fun extractOtp(text: String): String? {
        val lower = text.lowercase()
        val keywords = listOf("code", "otp", "verify", "verification", "pin", "passcode", "token")
        if (keywords.none { lower.contains(it) }) return null
        return Regex("\\b(\\d{4,8})\\b").find(text)?.groupValues?.getOrNull(1)
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }
}

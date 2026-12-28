package org.peerlink.app.mesh

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.RemoteInput

/**
 * Handles inline quick-reply and "Mark as Read" actions directly from Android
 * Bluetooth / Mesh message notifications (WhatsApp-style).
 */
class ChatNotificationActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_MARK_READ = "org.peerlink.action.CHAT_MARK_READ"
        const val ACTION_INLINE_REPLY = "org.peerlink.action.CHAT_INLINE_REPLY"
        const val EXTRA_CONVERSATION_ID = "conversationId"
        const val KEY_TEXT_REPLY = "key_text_reply"

        @Volatile
        var replyHandler: ((conversationId: String, text: String) -> Boolean)? = null
    }

    override fun onReceive(context: Context, intent: Intent) {
        val convId = intent.getStringExtra(EXTRA_CONVERSATION_ID) ?: return
        when (intent.action) {
            ACTION_MARK_READ -> {
                MeshMessageNotifier.clearConversation(context, convId)
            }
            ACTION_INLINE_REPLY -> {
                val results = RemoteInput.getResultsFromIntent(intent) ?: return
                val replyText = results.getCharSequence(KEY_TEXT_REPLY)?.toString()?.trim().orEmpty()
                if (replyText.isNotEmpty()) {
                    val sent = try {
                        replyHandler?.invoke(convId, replyText) ?: false
                    } catch (_: Throwable) {
                        false
                    }
                    if (sent) {
                        MeshMessageNotifier.clearConversation(context, convId)
                    } else {
                        MeshMessageNotifier.showMessage(
                            context,
                            "PeerLink",
                            "Open app to send reply to this device.",
                            convId
                        )
                    }
                }
            }
        }
    }
}

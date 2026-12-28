package org.peerlink.app.mesh

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import org.peerlink.peerlink.MainActivity
import java.util.concurrent.ConcurrentHashMap

/**
 * Posts WhatsApp-style grouped MessagingStyle Android notifications for incoming
 * PeerLink Mesh, Bitchat, and Bluetooth Classic (RFCOMM) messages.
 * Respects Android 13+ POST_NOTIFICATIONS runtime permission.
 */
object MeshMessageNotifier {
    const val CHANNEL_ID = "peerlink_chat_messages"
    private const val CHANNEL_NAME = "PeerLink Messages"
    private const val GROUP_KEY = "org.peerlink.CHAT_MESSAGES"
    private const val GROUP_SUMMARY_ID = 0x504C0001
    private const val MAX_STACKED_MESSAGES = 5

    private data class StackedMsg(val sender: String, val text: String, val timestampMs: Long)

    private val recentByConversation = ConcurrentHashMap<String, ArrayDeque<StackedMsg>>()

    fun clearConversation(context: Context, conversationId: String) {
        recentByConversation.remove(conversationId)
        try {
            val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            mgr.cancel(conversationId.hashCode() and 0x7FFFFFFF)
            if (recentByConversation.isEmpty()) {
                mgr.cancel(GROUP_SUMMARY_ID)
            }
        } catch (_: Throwable) {}
    }

    fun showMessage(context: Context, senderName: String, messageText: String, conversationId: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        try {
            val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && mgr.getNotificationChannel(CHANNEL_ID) == null) {
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Incoming offline mesh and Bluetooth messages"
                    enableVibration(true)
                    setShowBadge(true)
                }
                mgr.createNotificationChannel(ch)
            }

            val cleanSender = senderName.ifBlank { "PeerLink Peer" }
            val isBluetooth = conversationId.startsWith("bt:")
            val titleLabel = if (isBluetooth) "$cleanSender · Bluetooth" else cleanSender
            val preview = if (messageText.length > 240) messageText.take(240) + "…" else messageText
            val now = System.currentTimeMillis()

            val stack = recentByConversation.getOrPut(conversationId) { ArrayDeque() }
            synchronized(stack) {
                while (stack.size >= MAX_STACKED_MESSAGES) {
                    stack.removeFirst()
                }
                stack.addLast(StackedMsg(cleanSender, preview, now))
            }

            val me = Person.Builder().setName("You").build()
            val messagingStyle = NotificationCompat.MessagingStyle(me)
                .setConversationTitle(titleLabel)
            synchronized(stack) {
                for (m in stack) {
                    val person = Person.Builder().setName(m.sender).build()
                    messagingStyle.addMessage(m.text, m.timestampMs, person)
                }
            }

            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("conversationId", conversationId)
            }
            val pi = PendingIntent.getActivity(
                context,
                conversationId.hashCode(),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            // Mark as Read action
            val readIntent = Intent(context, ChatNotificationActionReceiver::class.java).apply {
                action = ChatNotificationActionReceiver.ACTION_MARK_READ
                putExtra(ChatNotificationActionReceiver.EXTRA_CONVERSATION_ID, conversationId)
            }
            val readPi = PendingIntent.getBroadcast(
                context,
                (conversationId.hashCode() xor 0x1111),
                readIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val markReadAction = NotificationCompat.Action.Builder(
                android.R.drawable.ic_menu_view,
                "Mark as Read",
                readPi
            ).build()

            // Inline Reply action (Android RemoteInput)
            val remoteInput = androidx.core.app.RemoteInput.Builder(ChatNotificationActionReceiver.KEY_TEXT_REPLY)
                .setLabel("Reply")
                .build()
            val replyIntent = Intent(context, ChatNotificationActionReceiver::class.java).apply {
                action = ChatNotificationActionReceiver.ACTION_INLINE_REPLY
                putExtra(ChatNotificationActionReceiver.EXTRA_CONVERSATION_ID, conversationId)
            }
            val replyFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val replyPi = PendingIntent.getBroadcast(
                context,
                (conversationId.hashCode() xor 0x2222),
                replyIntent,
                replyFlags
            )
            val replyAction = NotificationCompat.Action.Builder(
                android.R.drawable.ic_menu_send,
                "Reply",
                replyPi
            )
                .addRemoteInput(remoteInput)
                .setAllowGeneratedReplies(true)
                .build()

            val notificationBuilder = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_notify_chat)
                .setContentTitle(titleLabel)
                .setContentText(preview)
                .setSubText(if (isBluetooth) "Bluetooth" else "Mesh")
                .setStyle(messagingStyle)
                .setWhen(now)
                .setShowWhen(true)
                .setGroup(GROUP_KEY)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .addAction(markReadAction)
            if (isBluetooth) {
                notificationBuilder.addAction(replyAction)
            }
            val notification = notificationBuilder.build()

            mgr.notify(conversationId.hashCode() and 0x7FFFFFFF, notification)

            // Post matching group summary so Android 13-16 / HyperOS / Moto always display BT & Mesh messages reliably
            val activeCount = recentByConversation.size
            if (activeCount >= 1) {
                val summary = NotificationCompat.Builder(context, CHANNEL_ID)
                    .setSmallIcon(android.R.drawable.stat_notify_chat)
                    .setContentTitle("PeerLink Messages")
                    .setContentText(
                        if (activeCount == 1) preview else "$activeCount active conversations"
                    )
                    .setStyle(
                        NotificationCompat.InboxStyle()
                            .setSummaryText("$activeCount chats")
                    )
                    .setGroup(GROUP_KEY)
                    .setGroupSummary(true)
                    .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
                    .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                    .setAutoCancel(true)
                    .setContentIntent(pi)
                    .build()
                mgr.notify(GROUP_SUMMARY_ID, summary)
            }
        } catch (_: Throwable) {}
    }
}

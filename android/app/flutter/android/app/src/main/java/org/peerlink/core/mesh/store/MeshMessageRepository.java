package org.peerlink.core.mesh.store;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.peerlink.core.mesh.router.MeshRouter.ProtocolFamily;

/**
 * Thread-safe in-memory mesh conversation & message repository.
 * Honest delivery states: queued -> sent -> delivered -> read (or failed).
 * Never marks a message delivered until an actual protocol ACK arrives.
 */
public final class MeshMessageRepository {
    public enum DeliveryState {
        QUEUED,
        SENT,
        DELIVERED,
        READ,
        FAILED
    }

    public static final class Conversation {
        public final String conversationId;
        public final String title;
        public final String peerId;
        public final ProtocolFamily protocol;
        public final boolean isGroup;
        public final boolean isPublic;
        public final boolean isVerified;
        public final String lastMessagePreview;
        public final long updatedAtMs;
        public final int unreadCount;

        public Conversation(
            String conversationId,
            String title,
            String peerId,
            ProtocolFamily protocol,
            boolean isGroup,
            boolean isPublic,
            boolean isVerified,
            String lastMessagePreview,
            long updatedAtMs,
            int unreadCount
        ) {
            this.conversationId = conversationId;
            this.title = title;
            this.peerId = peerId;
            this.protocol = protocol;
            this.isGroup = isGroup;
            this.isPublic = isPublic;
            this.isVerified = isVerified;
            this.lastMessagePreview = lastMessagePreview;
            this.updatedAtMs = updatedAtMs;
            this.unreadCount = unreadCount;
        }
    }

    public static final class Message {
        public final String messageId;
        public final String conversationId;
        public final String senderPeerId;
        public final String senderName;
        public final String text;
        public final boolean isOutgoing;
        public final ProtocolFamily protocol;
        public final DeliveryState deliveryState;
        public final long timestampMs;
        public final int hopCount;

        public Message(
            String messageId,
            String conversationId,
            String senderPeerId,
            String senderName,
            String text,
            boolean isOutgoing,
            ProtocolFamily protocol,
            DeliveryState deliveryState,
            long timestampMs,
            int hopCount
        ) {
            this.messageId = messageId;
            this.conversationId = conversationId;
            this.senderPeerId = senderPeerId;
            this.senderName = senderName;
            this.text = text;
            this.isOutgoing = isOutgoing;
            this.protocol = protocol;
            this.deliveryState = deliveryState;
            this.timestampMs = timestampMs;
            this.hopCount = hopCount;
        }

        public Message withDeliveryState(DeliveryState newState) {
            return new Message(
                messageId, conversationId, senderPeerId, senderName, text,
                isOutgoing, protocol, newState, timestampMs, hopCount
            );
        }
    }

    private final Map<String, Conversation> conversations = new ConcurrentHashMap<>();
    private final Map<String, List<Message>> messagesByConv = new ConcurrentHashMap<>();

    public synchronized void upsertConversation(Conversation conv) {
        conversations.put(conv.conversationId, conv);
        messagesByConv.computeIfAbsent(conv.conversationId, k -> new ArrayList<>());
    }

    public synchronized void appendMessage(Message msg, String title, String peerId, boolean isPublic) {
        List<Message> list = messagesByConv.computeIfAbsent(msg.conversationId, k -> new ArrayList<>());
        for (Message existing : list) {
            if (existing.messageId.equals(msg.messageId)) return; // idempotent
        }
        list.add(msg);
        Conversation prev = conversations.get(msg.conversationId);
        int unread = prev == null ? (msg.isOutgoing ? 0 : 1) : (prev.unreadCount + (msg.isOutgoing ? 0 : 1));
        boolean verified = prev != null && prev.isVerified;
        boolean isGroup = prev != null && prev.isGroup;
        conversations.put(msg.conversationId, new Conversation(
            msg.conversationId,
            title != null && !title.isEmpty() ? title : (prev != null ? prev.title : msg.senderName),
            peerId != null && !peerId.isEmpty() ? peerId : (prev != null ? prev.peerId : msg.senderPeerId),
            msg.protocol,
            isGroup,
            isPublic,
            verified,
            msg.text,
            msg.timestampMs,
            unread
        ));
    }

    public synchronized void updateDeliveryState(String messageId, DeliveryState newState) {
        for (List<Message> list : messagesByConv.values()) {
            for (int i = 0; i < list.size(); i++) {
                Message m = list.get(i);
                if (m.messageId.equals(messageId)) {
                    list.set(i, m.withDeliveryState(newState));
                    return;
                }
            }
        }
    }

    public synchronized void markConversationRead(String conversationId) {
        Conversation prev = conversations.get(conversationId);
        if (prev != null && prev.unreadCount > 0) {
            conversations.put(conversationId, new Conversation(
                prev.conversationId, prev.title, prev.peerId, prev.protocol,
                prev.isGroup, prev.isPublic, prev.isVerified,
                prev.lastMessagePreview, prev.updatedAtMs, 0
            ));
        }
    }

    public synchronized List<Conversation> listConversations() {
        List<Conversation> out = new ArrayList<>(conversations.values());
        out.sort(Comparator.comparingLong((Conversation c) -> c.updatedAtMs).reversed());
        return Collections.unmodifiableList(out);
    }

    public synchronized List<Message> listMessages(String conversationId) {
        List<Message> list = messagesByConv.get(conversationId);
        if (list == null) return List.of();
        return Collections.unmodifiableList(new ArrayList<>(list));
    }
}

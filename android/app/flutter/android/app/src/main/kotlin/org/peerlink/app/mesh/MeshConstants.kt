package org.peerlink.app.mesh

import org.peerlink.core.mesh.bitchat.BitchatConstants
import java.util.UUID

/**
 * Shared Android BLE Mesh UUIDs and channel names.
 *
 * Profile A: Bitchat GATT interoperability profile (pinned 6fee30a5fb504822a8f67d76892f181862b6659c)
 * Profile B: PeerLink Native GATT profile (separate UUIDs so packets never collide)
 */
object MeshConstants {
    const val METHOD_CHANNEL = "org.peerlink/mesh"
    const val EVENT_CHANNEL = "org.peerlink/mesh_events"

    val CCCD_UUID: UUID = UUID.fromString(BitchatConstants.CCCD_UUID)

    // Profile A: Bitchat compatibility GATT service
    val BITCHAT_SERVICE_UUID: UUID = UUID.fromString(BitchatConstants.GATT_SERVICE_UUID)
    val BITCHAT_CHAR_UUID: UUID = UUID.fromString(BitchatConstants.GATT_CHARACTERISTIC_UUID)

    // Profile B: PeerLink Native Mesh GATT service ("PEERLINK" ASCII prefix, valid 8-4-4-4-12 UUID)
    val PEERLINK_SERVICE_UUID: UUID = UUID.fromString("7E1A0001-5045-4552-4C49-4E4B4D455348")
    val PEERLINK_CHAR_UUID: UUID = UUID.fromString("7E1A0002-5045-4552-4C49-4E4B4D455348")

    const val MAX_BLE_CONNECTIONS = 8
    const val DEFAULT_MTU = 512
    const val PUBLIC_BITCHAT_CONVERSATION_ID = "bitchat:public"
    const val PUBLIC_PEERLINK_CONVERSATION_ID = "peerlink:public"
}

package org.peerlink.app.mesh

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.peerlink.core.mesh.router.MeshRouter.ProtocolFamily

/**
 * MethodChannel & EventChannel bridge exposing UnifiedBleMeshRuntime to Flutter.
 */
class MeshBridge(context: Context) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null

    val runtime = UnifiedBleMeshRuntime(context.applicationContext) { event ->
        mainHandler.post {
            try {
                eventSink?.success(event)
            } catch (_: Throwable) {}
        }
    }

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MeshConstants.METHOD_CHANNEL)
            .setMethodCallHandler(this)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, MeshConstants.EVENT_CHANNEL)
            .setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        events?.success(mapOf("type" to "meshStatus", "status" to runtime.getStatus()))
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStatus" -> result.success(runtime.getStatus())
            "startMesh" -> result.success(runtime.start())
            "stopMesh" -> result.success(runtime.stop())
            "setVisibility" -> {
                runtime.setVisible(call.argument<Boolean>("visible") ?: true)
                result.success(runtime.getStatus())
            }
            "setRelayEnabled" -> {
                runtime.setRelayEnabled(call.argument<Boolean>("enabled") ?: true)
                result.success(runtime.getStatus())
            }
            "setBitchatInteropEnabled" -> {
                runtime.setBitchatInteropEnabled(call.argument<Boolean>("enabled") ?: true)
                result.success(runtime.getStatus())
            }
            "getPeers" -> result.success(runtime.getPeers())
            "connectPeer" -> {
                val addr = call.argument<String>("address") ?: ""
                result.success(runtime.connectPeer(addr))
            }
            "disconnectPeer" -> {
                val addr = call.argument<String>("address") ?: ""
                runtime.disconnectPeer(addr)
                result.success(true)
            }
            "startNoiseHandshake" -> {
                val peerId = call.argument<String>("peerId") ?: ""
                result.success(runtime.startNoiseHandshake(peerId))
            }
            "getConversations" -> result.success(runtime.getConversations())
            "getMessages" -> {
                val convId = call.argument<String>("conversationId") ?: ""
                result.success(runtime.getMessages(convId))
            }
            "markConversationRead" -> {
                val convId = call.argument<String>("conversationId") ?: ""
                runtime.markConversationReadAndSendReceipt(convId)
                result.success(true)
            }
            "sendPublicMessage" -> {
                val text = call.argument<String>("text") ?: ""
                val protoStr = call.argument<String>("protocol") ?: "PEERLINK_NATIVE"
                val proto = parseProtocol(protoStr)
                result.success(runtime.sendPublicMessage(text, proto))
            }
            "sendPrivateMessage" -> {
                val peerId = call.argument<String>("peerId") ?: ""
                val text = call.argument<String>("text") ?: ""
                val protoStr = call.argument<String>("protocol") ?: "PEERLINK_NATIVE"
                val proto = parseProtocol(protoStr)
                result.success(runtime.sendPrivateMessage(peerId, text, proto))
            }
            else -> result.notImplemented()
        }
    }

    private fun parseProtocol(value: String): ProtocolFamily {
        return if (value.uppercase().contains("BITCHAT")) {
            ProtocolFamily.BITCHAT_COMPAT
        } else {
            ProtocolFamily.PEERLINK_NATIVE
        }
    }
}

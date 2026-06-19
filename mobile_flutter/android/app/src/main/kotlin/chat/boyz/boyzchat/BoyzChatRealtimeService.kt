package chat.boyz.boyzchat

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

class BoyzChatRealtimeService : Service() {
    private val client = OkHttpClient.Builder()
        .pingInterval(25, TimeUnit.SECONDS)
        .retryOnConnectionFailure(true)
        .build()
    private val handler = Handler(Looper.getMainLooper())
    private var socket: WebSocket? = null
    private var running = false
    private var reconnectQueued = false
    private var connectionId = 0

    private var serverUrl = ""
    private var token = ""
    private var roomId = -1
    private var roomName = "BoyzChat"
    private var handle = ""
    private var nextNotificationId = 2000

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }

        serverUrl = intent?.getStringExtra(EXTRA_SERVER_URL)?.trimEnd('/') ?: serverUrl
        token = intent?.getStringExtra(EXTRA_TOKEN) ?: token
        roomId = intent?.getIntExtra(EXTRA_ROOM_ID, roomId) ?: roomId
        roomName = intent?.getStringExtra(EXTRA_ROOM_NAME)?.ifBlank { "BoyzChat" } ?: roomName
        handle = intent?.getStringExtra(EXTRA_HANDLE) ?: handle

        createChannels()

        if (serverUrl.isBlank() || token.isBlank() || roomId <= 0) {
            Log.w(TAG, "Missing realtime service config; stopping")
            stopSelf()
            return START_NOT_STICKY
        }

        running = true
        connect()
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        reconnectQueued = false
        handler.removeCallbacksAndMessages(null)
        socket?.close(1000, "service stopped")
        socket = null
        super.onDestroy()
    }

    private fun connect() {
        if (!running) return
        socket?.cancel()
        socket = null

        val wsUrl = websocketUrl() ?: run {
            stopSelf()
            return
        }
        val request = Request.Builder().url(wsUrl).build()
        val id = ++connectionId
        socket = client.newWebSocket(request, listenerFor(id))
    }

    private fun listenerFor(id: Int) = object : WebSocketListener() {
        override fun onOpen(webSocket: WebSocket, response: Response) {
            if (id != connectionId) return
            reconnectQueued = false
        }

        override fun onMessage(webSocket: WebSocket, text: String) {
            if (id == connectionId) handleSocketMessage(text)
        }

        override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
            if (running && id == connectionId) scheduleReconnect()
        }

        override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
            if (id != connectionId) return
            Log.w(TAG, "Realtime socket failed", t)
            if (running) scheduleReconnect()
        }
    }

    private fun scheduleReconnect() {
        if (reconnectQueued) return
        reconnectQueued = true
        handler.postDelayed({
            reconnectQueued = false
            connect()
        }, RECONNECT_DELAY_MS)
    }

    private fun handleSocketMessage(raw: String) {
        try {
            val root = JSONObject(raw)
            when (root.optString("type")) {
                "message" -> {
                    val message = root.optJSONObject("message") ?: return
                    val sender = message.optString("handle", "Someone")
                    if (sender == handle || appVisible) return
                    val body = notificationBody(sender, message.optString("content"))
                    showMessageNotification(sender, body)
                }
                "room.updated" -> {
                    val room = root.optJSONObject("room")
                    val updatedName = room?.optString("name")
                    if (!updatedName.isNullOrBlank()) {
                        roomName = updatedName
                    }
                }
            }
        } catch (error: Exception) {
            Log.w(TAG, "Could not parse realtime message", error)
        }
    }

    private fun notificationBody(sender: String, content: String): String {
        if (content.isBlank()) return "$sender sent a message"
        return try {
            val rich = JSONObject(content)
            when (rich.optString("kind")) {
                "image" -> "$sender sent a photo"
                "video" -> "$sender sent a video"
                "gif" -> "$sender sent a GIF"
                else -> rich.optString("caption").ifBlank { "$sender sent a message" }
            }
        } catch (_: Exception) {
            content.take(180)
        }
    }

    private fun websocketUrl(): String? {
        val wsBase = when {
            serverUrl.startsWith("https://") -> serverUrl.replaceFirst("https://", "wss://")
            serverUrl.startsWith("http://") -> serverUrl.replaceFirst("http://", "ws://")
            else -> return null
        }
        val encodedToken = URLEncoder.encode(token, "UTF-8")
        return "$wsBase/ws/rooms/$roomId?token=$encodedToken"
    }

    private fun createChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(
                MESSAGE_CHANNEL_ID,
                "BoyzChat messages",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "New BoyzChat message alerts"
            }
        )
    }

    private fun showMessageNotification(sender: String, body: String) {
        try {
            val notification = Notification.Builder(this, channelIdForMessages())
                .setSmallIcon(android.R.drawable.stat_notify_chat)
                .setContentTitle(sender)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setContentIntent(openAppIntent())
                .setAutoCancel(true)
                .build()
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(nextNotificationId++, notification)
        } catch (error: SecurityException) {
            Log.w(TAG, "Message notification blocked", error)
        }
    }

    private fun openAppIntent(): PendingIntent {
        val intent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        } ?: Intent(this, MainActivity::class.java)
        return PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun channelIdForMessages() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) MESSAGE_CHANNEL_ID else ""

    companion object {
        const val ACTION_START = "chat.boyz.boyzchat.START_REALTIME"
        const val ACTION_STOP = "chat.boyz.boyzchat.STOP_REALTIME"
        const val EXTRA_SERVER_URL = "server_url"
        const val EXTRA_TOKEN = "token"
        const val EXTRA_ROOM_ID = "room_id"
        const val EXTRA_ROOM_NAME = "room_name"
        const val EXTRA_HANDLE = "handle"

        private const val TAG = "BoyzChatRealtime"
        private const val MESSAGE_CHANNEL_ID = "boyzchat_messages"
        private const val RECONNECT_DELAY_MS = 3_000L

        @Volatile
        var appVisible: Boolean = false
    }
}

package chat.boyz.boyzchat

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "chat.boyz.boyzchat/realtime"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    requestNotificationPermissionIfNeeded()
                    val args = call.arguments as? Map<*, *>
                    if (args == null) {
                        result.error("bad_args", "Missing realtime service arguments", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(this, BoyzChatRealtimeService::class.java).apply {
                        action = BoyzChatRealtimeService.ACTION_START
                        putExtra(BoyzChatRealtimeService.EXTRA_SERVER_URL, args["serverUrl"] as? String ?: "")
                        putExtra(BoyzChatRealtimeService.EXTRA_TOKEN, args["token"] as? String ?: "")
                        putExtra(BoyzChatRealtimeService.EXTRA_ROOM_ID, (args["roomId"] as? Number)?.toInt() ?: -1)
                        putExtra(BoyzChatRealtimeService.EXTRA_ROOM_NAME, args["roomName"] as? String ?: "BoyzChat")
                        putExtra(BoyzChatRealtimeService.EXTRA_HANDLE, args["handle"] as? String ?: "")
                    }
                    startService(intent)
                    result.success(null)
                }
                "stop" -> {
                    stopService(Intent(this, BoyzChatRealtimeService::class.java))
                    result.success(null)
                }
                "setAppVisible" -> {
                    BoyzChatRealtimeService.appVisible = call.arguments as? Boolean ?: false
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        BoyzChatRealtimeService.appVisible = true
    }

    override fun onPause() {
        BoyzChatRealtimeService.appVisible = false
        super.onPause()
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 42)
        }
    }
}

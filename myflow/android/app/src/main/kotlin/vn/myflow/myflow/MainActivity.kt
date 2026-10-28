package vn.myflow.myflow

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import java.io.IOException

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // The share plugin opens incoming streams while attaching to the activity.
        // Reject expired/missing URI grants before that synchronous native callback.
        val rejected = !canReadSharedStreams(intent)
        if (rejected) setIntent(Intent(Intent.ACTION_MAIN))
        super.onCreate(savedInstanceState)
        if (rejected) explainUnreadableShare()
        // Keep only a foreground DEBUG QA activity awake; production and release QA behave normally.
        if (packageName.endsWith(".qa") && (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    override fun onNewIntent(intent: Intent) {
        if (!canReadSharedStreams(intent)) {
            explainUnreadableShare()
            return
        }
        try {
            super.onNewIntent(intent)
        } catch (_: SecurityException) {
            // A provider may revoke the grant between preflight and plugin dispatch.
            explainUnreadableShare()
        }
    }

    @Suppress("DEPRECATION")
    private fun canReadSharedStreams(incoming: Intent?): Boolean {
        if (incoming == null) return true
        return try {
            val uris: List<Uri> = when (incoming.action) {
                Intent.ACTION_SEND -> listOfNotNull(incoming.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
                Intent.ACTION_SEND_MULTIPLE -> incoming.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: emptyList()
                Intent.ACTION_VIEW -> if (incoming.type != null) listOfNotNull(incoming.data) else emptyList()
                else -> emptyList()
            }
            uris.all { uri ->
                contentResolver.openAssetFileDescriptor(uri, "r")?.use { true } ?: false
            }
        } catch (_: SecurityException) {
            false
        } catch (_: IOException) {
            false
        } catch (_: IllegalArgumentException) {
            false
        } catch (_: UnsupportedOperationException) {
            false
        }
    }

    private fun explainUnreadableShare() {
        Toast.makeText(this, "Không đọc được ảnh chia sẻ. Hãy chọn lại ảnh trong MyFlow.", Toast.LENGTH_LONG).show()
    }
}

package app.openauthenticator

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import androidx.activity.result.ActivityResultLauncher
import androidx.browser.auth.AuthTabIntent
import androidx.browser.customtabs.CustomTabsIntent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var pendingAuthSession = false

    private val authTabLauncher: ActivityResultLauncher<Intent> =
        AuthTabIntent.registerActivityResultLauncher(this) { result ->
            pendingAuthSession = false
            when (result.resultCode) {
                AuthTabIntent.RESULT_OK -> {
                    val resultUri = result.resultUri
                    if (resultUri != null) dispatchAppLink(resultUri)
                }
            }
        }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.openauthenticator.webauth").setMethodCallHandler { call, result ->
            when (call.method) {
                "authenticate" -> authenticate(call, result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.openauthenticator.storage_recovery").setMethodCallHandler { call, result ->
            when (call.method) {
                "clearRestoredEncryptedSharedPreferences" -> clearRestoredEncryptedSharedPreferences(result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.openauthenticator.clipboard").setMethodCallHandler { call, result ->
            when (call.method) {
                "setSensitiveText" -> setSensitiveText(call, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun authenticate(call: MethodCall, result: MethodChannel.Result) {
        if (pendingAuthSession) {
            result.error("already_running", "A web authentication session is already running.", null)
            return
        }
        val url = call.argument<String>("url")
        val callbackUrlScheme = call.argument<String>("callbackUrlScheme")
        if (url.isNullOrBlank() || callbackUrlScheme.isNullOrBlank()) {
            result.error("invalid_arguments", "Expected non-empty url and callbackUrlScheme arguments.", null)
            return
        }
        val uri = Uri.parse(url)
        pendingAuthSession = true
        try {
            AuthTabIntent.Builder()
                .build()
                .launch(authTabLauncher, uri, callbackUrlScheme)
            result.success(null)
        } catch (ex: Exception) {
            try {
                pendingAuthSession = false
                CustomTabsIntent.Builder()
                    .build()
                    .launchUrl(this, uri)
                result.success(null)
            } catch (fallbackEx: Exception) {
                result.error("launch_failed", fallbackEx.localizedMessage ?: ex.localizedMessage, null)
            }
        }
    }

    private fun dispatchAppLink(uri: Uri) {
        val intent = Intent(Intent.ACTION_VIEW, uri)
        intent.addCategory(Intent.CATEGORY_BROWSABLE)
        intent.addCategory(Intent.CATEGORY_DEFAULT)
        super.onNewIntent(intent)
    }

    private fun clearRestoredEncryptedSharedPreferences(result: MethodChannel.Result) {
        try {
            deleteSharedPreferences("app.openauthenticator")
            deleteSharedPreferences("app.openauthenticator.debug")
            result.success(null)
        } catch (ex: Exception) {
            result.error("clear_failed", ex.localizedMessage, null)
        }
    }

    // Flags the clip as sensitive, so that Android 13+ hides it in the clipboard preview.
    // See https://developer.android.com/develop/ui/views/touch-and-input/copy-paste#SensitiveContent.
    private fun setSensitiveText(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text")
        if (text == null) {
            result.error("invalid_arguments", "Expected a text argument.", null)
            return
        }
        try {
            val clip = ClipData.newPlainText("", text)
            clip.description.extras = PersistableBundle().apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
                } else {
                    putBoolean("android.content.extra.IS_SENSITIVE", true)
                }
            }
            val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
            clipboard.setPrimaryClip(clip)
            result.success(null)
        } catch (ex: Exception) {
            result.error("clipboard_error", ex.localizedMessage, null)
        }
    }
}

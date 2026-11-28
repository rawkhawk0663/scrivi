package app.scrivi.scrivi

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// „In Scrivi bearbeiten“ aus Volti: Volti öffnet den Link scrivi://open?path=<Datei>.
/// Der Pfad geht über den Kanal „scrivi/link“ an Scrivi (beim Start abholen, später „open“).
class MainActivity : FlutterActivity() {
    private var link: MethodChannel? = null
    private var initial: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initial = pathOf(intent)
        link = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "scrivi/link").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "initial") {
                    result.success(initial)
                    initial = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        pathOf(intent)?.let { link?.invokeMethod("open", it) }
    }

    private fun pathOf(i: Intent?): String? {
        val data = i?.data ?: return null
        if (data.scheme != "scrivi") return null
        return data.getQueryParameter("path")
    }
}

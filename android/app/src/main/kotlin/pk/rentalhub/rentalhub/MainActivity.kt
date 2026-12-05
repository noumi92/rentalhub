package pk.rentalhub.rentalhub

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var secuGenBridge: SecuGenBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        secuGenBridge = SecuGenBridge(applicationContext)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SecuGenBridge.CHANNEL
        ).setMethodCallHandler(secuGenBridge)
    }

    override fun onDestroy() {
        secuGenBridge?.closeInternal()
        secuGenBridge = null
        super.onDestroy()
    }
}

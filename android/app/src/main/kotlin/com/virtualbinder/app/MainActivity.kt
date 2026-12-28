package com.virtualbinder.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "virtualbinder/window")
            .setMethodCallHandler { call, result ->
                if (call.method == "leave") {
                    result.success(null)
                    finishAndRemoveTask()
                } else {
                    result.notImplemented()
                }
            }
    }
}

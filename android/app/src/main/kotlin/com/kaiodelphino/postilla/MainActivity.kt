package com.kaiodelphino.postilla

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var permissionCallback: ((Boolean) -> Unit)? = null
    private var audio: AudioChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Everything the app asks of the system goes through its own channels (ARQ-73).
        audio = AudioChannel(this, flutterEngine.dartExecutor.binaryMessenger) { cb ->
            if (Build.VERSION.SDK_INT < 33) {
                cb(true)
            } else {
                permissionCallback?.invoke(false)
                permissionCallback = cb
                ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        audio?.release()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (requestCode == 1001) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            val cb = permissionCallback
            permissionCallback = null
            cb?.invoke(granted)
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
}

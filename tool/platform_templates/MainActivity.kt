package io.hanlink.hanlink

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "io.hanlink.app/platform"
    private val streamChannelName = "io.hanlink.app/stream"
    private val rustDeskPackage = "com.carriez.flutter_hbb"

    private val mainHandler = Handler(Looper.getMainLooper())
    private val streamExecutor = Executors.newSingleThreadExecutor()

    private var pendingPermissionResult: MethodChannel.Result? = null

    private val requestProjectionCode = 45910

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != requestProjectionCode) return
        try {
            val granted = resultCode == Activity.RESULT_OK && data != null
            if (granted && data != null) {
                HanLinkCaptureService.lastResultCode = resultCode
                HanLinkCaptureService.lastResultData = data
            }
            val pending = pendingPermissionResult
            pendingPermissionResult = null
            if (pending != null) {
                val message = if (granted) "ok" else "User cancelled screen capture permission"
                safeSuccess(pending, mapOf("granted" to granted, "message" to message))
            }
        } catch (e: Exception) {
            val pending = pendingPermissionResult
            pendingPermissionResult = null
            if (pending != null) {
                safeSuccess(
                    pending,
                    mapOf("granted" to false, "message" to "Screen capture permission callback failed")
                )
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isPackageInstalled" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg == null) {
                            result.error("BAD_ARGS", "packageName is required", null)
                        } else {
                            result.success(isPackageInstalled(pkg))
                        }
                    }
                    "openApp" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg == null) {
                            result.error("BAD_ARGS", "packageName is required", null)
                        } else {
                            result.success(openApp(pkg))
                        }
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("BAD_ARGS", "url is required", null)
                        } else {
                            result.success(openUrl(url))
                        }
                    }
                    "launchRustDesk" -> {
                        val target = call.argument<String>("target")?.trim()
                        if (target.isNullOrEmpty()) {
                            result.error("BAD_ARGS", "target is required", null)
                        } else {
                            launchRustDesk(target, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, streamChannelName)
            .setMethodCallHandler { call, result ->
                handleStreamCall(call, result)
            }
    }

    override fun onDestroy() {
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        if (pending != null) {
            safeSuccess(
                pending,
                mapOf(
                    "granted" to false,
                    "message" to "Activity destroyed before screen capture permission result"
                )
            )
        }
        try {
            streamExecutor.shutdown()
        } catch (e: Exception) {
            // Ignore executor shutdown errors.
        }
        super.onDestroy()
    }

    private fun handleStreamCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isCaptureSupported" -> {
                safeSuccess(result, true)
            }
            "requestScreenPermission" -> {
                requestScreenPermission(result)
            }
            "startCapture" -> {
                startCapture(result)
            }
            "captureFrame" -> {
                val quality = call.argument<Number>("quality")?.toInt() ?: 60
                captureFrame(quality, result)
            }
            "stopCapture" -> {
                try {
                    HanLinkCaptureService.stopService(this)
                } catch (e: Exception) {
                    // Ignore stop errors.
                }
                safeSuccess(result, true)
            }
            "mouseMove" -> {
                val nx = call.argument<Number>("nx")?.toDouble() ?: 0.0
                val ny = call.argument<Number>("ny")?.toDouble() ?: 0.0
                val svc = HanLinkInputService.instance
                val ok = if (svc != null) {
                    try {
                        svc.mouseMove(nx, ny)
                    } catch (e: Exception) {
                        false
                    }
                } else {
                    false
                }
                safeSuccess(result, ok)
            }
            "mouseButton" -> {
                val button = call.argument<Number>("button")?.toInt() ?: 0
                val down = call.argument<Boolean>("down") ?: false
                val svc = HanLinkInputService.instance
                val ok = if (svc != null) {
                    try {
                        svc.mouseButton(button, down)
                    } catch (e: Exception) {
                        false
                    }
                } else {
                    false
                }
                safeSuccess(result, ok)
            }
            "mouseScroll" -> {
                val dx = call.argument<Number>("dx")?.toDouble() ?: 0.0
                val dy = call.argument<Number>("dy")?.toDouble() ?: 0.0
                val svc = HanLinkInputService.instance
                val ok = if (svc != null) {
                    try {
                        svc.mouseScroll(dx, dy)
                    } catch (e: Exception) {
                        false
                    }
                } else {
                    false
                }
                safeSuccess(result, ok)
            }
            "keyEvent" -> {
                val key = call.argument<String>("key") ?: ""
                val down = call.argument<Boolean>("down") ?: true
                val ctrl = call.argument<Boolean>("ctrl") ?: false
                val alt = call.argument<Boolean>("alt") ?: false
                val shift = call.argument<Boolean>("shift") ?: false
                val meta = call.argument<Boolean>("meta") ?: false
                val svc = HanLinkInputService.instance
                val ok = if (svc != null) {
                    try {
                        svc.keyEvent(key, down, ctrl, alt, shift, meta)
                    } catch (e: Exception) {
                        false
                    }
                } else {
                    false
                }
                safeSuccess(result, ok)
            }
            "textInput" -> {
                val text = call.argument<String>("text") ?: ""
                val svc = HanLinkInputService.instance
                val ok = if (svc != null) {
                    try {
                        svc.textInput(text)
                    } catch (e: Exception) {
                        false
                    }
                } else {
                    false
                }
                safeSuccess(result, ok)
            }
            "openScreenSettings" -> {
                val ok = try {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName")
                    )
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    true
                } catch (e: Exception) {
                    false
                }
                safeSuccess(result, ok)
            }
            "openAccessibilitySettings" -> {
                val ok = try {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    true
                } catch (e: Exception) {
                    false
                }
                safeSuccess(result, ok)
            }
            "isAccessibilityEnabled" -> {
                safeSuccess(result, HanLinkInputService.instance != null)
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun requestScreenPermission(result: MethodChannel.Result) {
        val previous = pendingPermissionResult
        pendingPermissionResult = null
        if (previous != null) {
            safeSuccess(
                previous,
                mapOf("granted" to false, "message" to "Superseded by a newer permission request")
            )
        }
        try {
            val projectionManager =
                getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val intent = projectionManager.createScreenCaptureIntent()
            pendingPermissionResult = result
            startActivityForResult(intent, requestProjectionCode)
        } catch (e: Exception) {
            if (pendingPermissionResult === result) {
                pendingPermissionResult = null
                safeSuccess(
                    result,
                    mapOf(
                        "granted" to false,
                        "message" to (e.message ?: "Failed to request screen capture permission")
                    )
                )
            }
        }
    }

    private fun startCapture(result: MethodChannel.Result) {
        if (HanLinkCaptureService.isReady && HanLinkCaptureService.instance != null) {
            safeSuccess(result, true)
            return
        }
        if (HanLinkCaptureService.lastResultData == null) {
            safeSuccess(result, false)
            return
        }
        try {
            HanLinkCaptureService.startService(this)
        } catch (e: Exception) {
            safeSuccess(result, false)
            return
        }
        try {
            streamExecutor.execute {
                var ready = HanLinkCaptureService.isReady && HanLinkCaptureService.instance != null
                var attempts = 0
                while (!ready && attempts < 20) {
                    try {
                        Thread.sleep(100)
                    } catch (e: InterruptedException) {
                        Thread.currentThread().interrupt()
                        break
                    }
                    ready = HanLinkCaptureService.isReady && HanLinkCaptureService.instance != null
                    attempts++
                }
                val finalReady = ready
                mainHandler.post {
                    safeSuccess(result, finalReady)
                }
            }
        } catch (e: Exception) {
            safeSuccess(result, false)
        }
    }

    private fun captureFrame(quality: Int, result: MethodChannel.Result) {
        try {
            streamExecutor.execute {
                val frame = try {
                    HanLinkCaptureService.instance?.captureJpeg(quality)
                } catch (e: Exception) {
                    null
                }
                mainHandler.post {
                    if (frame != null) {
                        safeSuccess(result, frame)
                    } else {
                        safeError(result, "NO_FRAME", "No frame available", null)
                    }
                }
            }
        } catch (e: Exception) {
            safeError(result, "NO_FRAME", "No frame available", null)
        }
    }

    private fun safeSuccess(result: MethodChannel.Result, value: Any?) {
        try {
            result.success(value)
        } catch (e: Exception) {
            // Channel may already be detached; never throw back to caller.
        }
    }

    private fun safeError(result: MethodChannel.Result, code: String, message: String, details: Any?) {
        try {
            result.error(code, message, details)
        } catch (e: Exception) {
            // Channel may already be detached; never throw back to caller.
        }
    }

    @Suppress("DEPRECATION")
    private fun isPackageInstalled(packageName: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                packageManager.getPackageInfo(packageName, 0)
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun openApp(packageName: String): Boolean {
        return try {
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            if (launchIntent == null) {
                false
            } else {
                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(launchIntent)
                true
            }
        } catch (e: Exception) {
            false
        }
    }

    private fun openUrl(url: String): Boolean {
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun tryStart(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun launchRustDesk(target: String, result: MethodChannel.Result) {
        if (!isPackageInstalled(rustDeskPackage)) {
            result.success(
                hashMapOf<String, Any>(
                    "launched" to false,
                    "packageInstalled" to false,
                    "method" to "not_installed",
                    "message" to "RustDesk Android client (com.carriez.flutter_hbb) is not installed"
                )
            )
            return
        }

        val encoded = Uri.encode(target, ":.@")
        val deepLinks = listOf(
            "rustdesk://connection/new/$encoded",
            "rustdesk://$encoded",
            "rustdesk://connect/$encoded"
        )

        for (uri in deepLinks) {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri)).apply {
                setPackage(rustDeskPackage)
            }
            if (tryStart(intent)) {
                result.success(
                    hashMapOf<String, Any>(
                        "launched" to true,
                        "packageInstalled" to true,
                        "method" to "deep_link",
                        "message" to "Opened RustDesk connection $target"
                    )
                )
                return
            }
        }

        for (uri in deepLinks) {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri)).apply {
                setClassName(rustDeskPackage, "$rustDeskPackage.MainActivity")
            }
            if (tryStart(intent)) {
                result.success(
                    hashMapOf<String, Any>(
                        "launched" to true,
                        "packageInstalled" to true,
                        "method" to "explicit_activity_uri",
                        "message" to "Opened RustDesk connection $target (enter it manually if not auto-filled)"
                    )
                )
                return
            }
        }

        val openedMain = openApp(rustDeskPackage)
        val method = if (openedMain) "main_activity_fallback" else "failed"
        val message = if (openedMain) {
            "Opened RustDesk main screen, please enter $target manually to connect"
        } else {
            "Unable to launch RustDesk, please check whether it is installed"
        }
        result.success(
            hashMapOf<String, Any>(
                "launched" to openedMain,
                "packageInstalled" to true,
                "method" to method,
                "message" to message
            )
        )
    }
}

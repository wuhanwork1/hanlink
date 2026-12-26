package io.hanlink.hanlink

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "io.hanlink.app/platform"
    private val rustDeskPackage = "com.carriez.flutter_hbb"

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
                    "message" to "未安装 RustDesk 安卓客户端（com.carriez.flutter_hbb）"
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
                        "message" to "已唤起 RustDesk 连接 $target"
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
                        "message" to "已打开 RustDesk 连接 $target（若未自动填入请手动输入）"
                    )
                )
                return
            }
        }

        val openedMain = openApp(rustDeskPackage)
        result.success(
            hashMapOf<String, Any>(
                "launched" to openedMain,
                "packageInstalled" to true,
                "method" to if (openedMain) "main_activity_fallback" else "failed",
                "message" to if (openedMain)
                    "已打开 RustDesk 主界面，请手动输入 $target 连接"
                else
                    "无法启动 RustDesk，请检查是否已安装"
            )
        )
    }
}

package io.determine.shuiyuan_flow

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

@Suppress("DEPRECATION")
fun MainActivity.registerUpdates(engine: FlutterEngine) {
    val file = File(cacheDir, "updates/release.apk")
    MethodChannel(engine.dartExecutor.binaryMessenger, "flow/update").setMethodCallHandler { call, result ->
        when (call.method) {
            "path" -> {
                file.parentFile!!.mkdirs()
                result.success(file.path)
            }
            "install" -> {
                val digest = call.argument<String>("digest")
                val version = call.argument<String>("version")
                Thread {
                    val checked = runCatching {
                        val hash = MessageDigest.getInstance("SHA-256")
                        file.inputStream().buffered().use { input ->
                            val bytes = ByteArray(65536)
                            while (true) {
                                val n = input.read(bytes)
                                if (n < 0) break
                                hash.update(bytes, 0, n)
                            }
                        }
                        check(hash.digest().joinToString("") { "%02x".format(it) } == digest) { "文件校验失败，请重新下载" }
                        val flags = PackageManager.GET_SIGNATURES
                        val apk = packageManager.getPackageArchiveInfo(file.path, flags) ?: error("无法识别安装包")
                        val current = packageManager.getPackageInfo(packageName, flags)
                        check(apk.packageName == packageName && apk.versionName == version && apk.versionCode > current.versionCode) { "包名或版本不匹配，已停止安装" }
                        check(!apk.signatures.isNullOrEmpty() && apk.signatures.contentEquals(current.signatures)) { "签名与当前安装包不同，请等待同签名版本" }
                    }
                    runOnUiThread {
                        try {
                            checked.getOrThrow()
                            if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                                result.success(false)
                            } else {
                                val uri = FileProvider.getUriForFile(this, "$packageName.sharedimages", file)
                                startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri,"application/vnd.android.package-archive")
                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            result.error("install", if(e is IllegalStateException) e.message else "无法启动安装，请检查系统权限", null)
                        }
                    }
                }.start()
            }
            else -> result.notImplemented()
        }
    }
}

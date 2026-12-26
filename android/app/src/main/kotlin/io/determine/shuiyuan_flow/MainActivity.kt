package io.determine.shuiyuan_flow

import android.content.Intent
import android.graphics.BitmapFactory
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pending: Pair<ByteArray, MethodChannel.Result>? = null
    private val saveRequest = 4127

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        registerUpdates(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "flow/files").setMethodCallHandler { call, result ->
            val data = call.arguments as? ByteArray
            if (data == null || pending != null) {
                result.error("busy", "请先完成当前操作", null)
                return@setMethodCallHandler
            }
            val backup = call.method == "backup"
            val type = if (backup) "application/json" else {
                val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(data, 0, data.size, options)
                options.outMimeType
            }
            if (type == null || (!backup && !type.startsWith("image/"))) {
                result.error("format", "不支持的图片格式", null)
                return@setMethodCallHandler
            }
            val ext = android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(type)
                ?: if (backup) "json" else "img"
            val name = "shuiyuan-${System.currentTimeMillis()}.$ext"
            if (call.method == "share") {
                Thread {
                    try {
                        val dir = File(cacheDir, "shared-images").apply { mkdirs() }
                        dir.listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86400000L }
                            ?.forEach { it.delete() }
                        val file = File(dir, name).apply { writeBytes(data) }
                        val uri = FileProvider.getUriForFile(this, "$packageName.sharedimages", file)
                        val send = Intent(Intent.ACTION_SEND).setType(type)
                            .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        runOnUiThread {
                            try {
                                startActivity(Intent.createChooser(send, "分享图片"))
                                result.success(true)
                            } catch (_: Exception) { result.error("share", "无法打开分享菜单", null) }
                        }
                    } catch (_: Exception) {
                        runOnUiThread { result.error("share", "无法准备图片", null) }
                    }
                }.start()
            } else {
                pending = data to result
                try {
                    startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE).setType(type)
                        .putExtra(Intent.EXTRA_TITLE, name), saveRequest)
                } catch (_: Exception) {
                    pending = null
                    result.error("picker", "无法打开文件选择器", null)
                }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != saveRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (bytes, result) = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        Thread {
            try {
                checkNotNull(contentResolver.openOutputStream(uri)).use { it.write(bytes) }
                runOnUiThread { result.success(true) }
            } catch (_: Exception) {
                runOnUiThread { result.error("write", "保存失败，请检查空间和目录权限", null) }
            }
        }.start()
    }
}

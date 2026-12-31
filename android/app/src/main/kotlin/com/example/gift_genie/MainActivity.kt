package com.example.gift_genie

import io.flutter.embedding.android.FlutterActivity

import android.content.Intent
import android.graphics.Bitmap
import android.provider.MediaStore
import android.provider.OpenableColumns
import java.io.ByteArrayOutputStream
import android.speech.RecognizerIntent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "gift_genie/speech")
            .setMethodCallHandler { call, result ->
                when {
                    call.method !in setOf("listen","Camera","Photos","Files") -> result.notImplemented()
                    pending != null -> result.error("busy", "Already listening", null)
                    else -> {
                        pending = result
                        val intent = when (call.method) {
                            "Camera" -> Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                            "Photos", "Files" -> Intent(Intent.ACTION_GET_CONTENT)
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .setType(if (call.method == "Photos") "image/*" else "*/*")
                            else -> Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        }
                        try {
                            startActivityForResult(intent, if (call.method == "listen") 7291 else 7292)
                        } catch (error: android.content.ActivityNotFoundException) {
                            pending = null
                            result.error("unavailable", "Speech unavailable", null)
                        } catch (error: SecurityException) {
                            pending = null
                            result.error("denied", "Speech blocked", null)
                        }
                    }
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7292) {
            val callback = pending ?: return
            pending = null
            if (resultCode != RESULT_OK || data == null) {
                callback.success(null)
                return
            }
            Thread {
                try {
                    val bytes = ByteArrayOutputStream()
                    val uri = data.data
                    var name = "Camera.jpg"
                    if (uri == null) {
                        val photo = data.extras?.get("data") as? Bitmap ?: error("No photo")
                        photo.compress(Bitmap.CompressFormat.JPEG, 90, bytes)
                    } else {
                        require(uri.scheme == "content")
                        name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME),
                            null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
                            ?: "Attachment"
                        contentResolver.openInputStream(uri)?.use { stream ->
                            val buffer = ByteArray(8192)
                            while (true) {
                                val count = stream.read(buffer)
                                if (count <= 0) break
                                require(bytes.size() + count <= 5242880)
                                bytes.write(buffer, 0, count)
                            }
                        }
                    }
                    require(bytes.size() > 0)
                    val payload = mapOf("name" to name, "bytes" to bytes.toByteArray())
                    runOnUiThread { callback.success(payload) }
                } catch (e: Exception) {
                    runOnUiThread { callback.error("attachment","Choose a readable file up to 5 MB",null) }
                }
            }.start()
        }
        if (requestCode == 7291) {
            val words = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
            pending?.success(if (resultCode == RESULT_OK) words?.firstOrNull() else null)
            pending = null
        }
    }
}

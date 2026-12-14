package com.rom2na.esma3

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.media.audiofx.Visualizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import org.json.JSONObject
import java.io.File

class MainActivity : FlutterActivity() {

    private val ytChannel = "sada/yt"
    private val dlChannel = "sada/dl"
    private val vizChannel = "esma3/viz"
    private val vizStream = "esma3/vizStream"

    private var methodChannel: MethodChannel? = null
    private var dlSink: EventChannel.EventSink? = null
    private var vizSink: EventChannel.EventSink? = null
    private var visualizer: Visualizer? = null
    private var pendingPermission: MethodChannel.Result? = null

    @Volatile
    private var ytReady = false

    override fun onCreate(savedInstanceState: Bundle?) {
        val prev = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                File(filesDir, "esma3_crash.txt").writeText(
                    System.currentTimeMillis().toString() + "\n" +
                        android.util.Log.getStackTraceString(error)
                )
            } catch (_: Throwable) {
            }
            prev?.uncaughtException(thread, error)
        }
        super.onCreate(savedInstanceState)
    }

    /// تهيئة yt-dlp بتحصل أول ما نحتاجها بس، مش وقت فتح التطبيق.
    private fun ensureYt(): Boolean {
        if (ytReady) return true
        return try {
            YoutubeDL.getInstance().init(applicationContext)
            ytReady = true
            true
        } catch (t: Throwable) {
            false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // قناة البحث/التحميل: بتتسجل الأول وبشكل مباشر، من غير أي try حوالينها
        val ytMc = MethodChannel(messenger, ytChannel)
        methodChannel = ytMc
        ytMc.setMethodCallHandler { call, result ->
            try {
                handleYt(call, result)
            } catch (t: Throwable) {
                try {
                    result.error("handler_failed", t.message ?: "خطأ غير متوقع", null)
                } catch (_: Throwable) {
                }
            }
        }

        try {
            EventChannel(messenger, dlChannel).setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(args: Any?, sink: EventChannel.EventSink?) { dlSink = sink }
                override fun onCancel(args: Any?) { dlSink = null }
            })
        } catch (t: Throwable) {
        }

        try {
        MethodChannel(messenger, vizChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestAudioPermission" -> requestAudioPermission(result)
                "start" -> {
                    val sid = call.argument<Int>("sessionId") ?: 0
                    result.success(startVisualizer(sid))
                }
                "stop" -> { stopVisualizer(); result.success(true) }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, vizStream).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink?) { vizSink = sink }
            override fun onCancel(args: Any?) { vizSink = null }
        })
        } catch (t: Throwable) {
        }
    }

    // ---------------- yt-dlp ----------------

    private fun handleYt(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "search" -> {
                val q = call.argument<String>("query") ?: ""
                val limit = call.argument<Int>("limit") ?: 20
                Thread {
                    if (!ensureYt()) {
                        runOnUiThread { result.error("yt_unavailable", "محرك يوتيوب مش جاهز", null) }
                        return@Thread
                    }
                    try {
                        val req = YoutubeDLRequest("ytsearch$limit:$q")
                        req.addOption("--dump-json")
                        req.addOption("--flat-playlist")
                        req.addOption("--no-warnings")
                        req.addOption("--ignore-errors")
                        req.addOption("--extractor-args", "youtube:player_client=android,ios,web_safari")
                        val res = YoutubeDL.getInstance().execute(req)
                        val out = ArrayList<Map<String, Any?>>()
                        res.out?.lineSequence()?.forEach { line ->
                            val s = line.trim()
                            if (s.startsWith("{")) {
                                try {
                                    val o = JSONObject(s)
                                    val id = o.optString("id")
                                    if (id.length == 11) {
                                        out.add(
                                            mapOf(
                                                "id" to id,
                                                "title" to o.optString("title"),
                                                "artist" to o.optString("uploader")
                                                    .ifEmpty { o.optString("channel") },
                                                "duration" to o.optInt("duration", 0),
                                                "views" to o.optLong("view_count", 0),
                                                "thumb" to "https://i.ytimg.com/vi/$id/hqdefault.jpg"
                                            )
                                        )
                                    }
                                } catch (_: Exception) {}
                            }
                        }
                        if (out.isEmpty()) {
                            val why = (res.err ?: "").trim().take(400)
                            runOnUiThread {
                                result.error(
                                    "no_results",
                                    if (why.isEmpty()) "yt-dlp رجّع صفر نتايج (exit ${res.exitCode})" else why,
                                    null
                                )
                            }
                        } else {
                            runOnUiThread { result.success(out) }
                        }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("search_failed", e.message ?: "بحث فشل", null) }
                    }
                }.start()
            }

            "extract" -> {
                val id = call.argument<String>("id") ?: ""
                Thread {
                    if (!ensureYt()) {
                        runOnUiThread { result.error("yt_unavailable", "محرك يوتيوب مش جاهز", null) }
                        return@Thread
                    }
                    try {
                        val req = YoutubeDLRequest("https://www.youtube.com/watch?v=$id")
                        req.addOption("-f", "bestaudio[ext=m4a]/bestaudio/best")
                        req.addOption("--dump-json")
                        req.addOption("--no-playlist")
                        req.addOption("--no-warnings")
                        req.addOption("--extractor-args", "youtube:player_client=android,ios,web_safari")
                        val res = YoutubeDL.getInstance().execute(req)
                        var url = ""
                        res.out?.lineSequence()?.forEach { line ->
                            val s = line.trim()
                            if (s.startsWith("{")) {
                                val o = JSONObject(s)
                                if (o.has("url")) url = o.optString("url")
                            }
                        }
                        if (url.isEmpty()) {
                            val why = (res.err ?: "").trim().take(400)
                            runOnUiThread {
                                result.error(
                                    "extract_failed",
                                    if (why.isEmpty()) "مفيش رابط صوت (exit ${res.exitCode})" else why,
                                    null
                                )
                            }
                        } else {
                            runOnUiThread { result.success(url) }
                        }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("extract_failed", e.message ?: "استخراج فشل", null) }
                    }
                }.start()
            }

            "download" -> {
                val id = call.argument<String>("id") ?: ""
                val dir = call.argument<String>("dir") ?: filesDir.absolutePath
                Thread {
                    if (!ensureYt()) {
                        runOnUiThread { result.error("yt_unavailable", "محرك يوتيوب مش جاهز", null) }
                        return@Thread
                    }
                    try {
                        val folder = File(dir)
                        if (!folder.exists()) folder.mkdirs()
                        val req = YoutubeDLRequest("https://www.youtube.com/watch?v=$id")
                        req.addOption("-f", "bestaudio[ext=m4a]/bestaudio/best")
                        req.addOption("-o", "$dir/%(id)s.%(ext)s")
                        req.addOption("--no-playlist")
                        req.addOption("--no-warnings")
                        YoutubeDL.getInstance().execute(req) { progress, _, _ ->
                            runOnUiThread {
                                dlSink?.success(mapOf("id" to id, "pct" to progress))
                            }
                        }
                        val found = folder.listFiles()?.firstOrNull { it.name.startsWith(id) }
                        runOnUiThread {
                            if (found != null) result.success(found.absolutePath)
                            else result.error("download_failed", "الملف مش موجود", null)
                        }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("download_failed", e.message ?: "تنزيل فشل", null) }
                    }
                }.start()
            }

            else -> result.notImplemented()
        }
    }

    // ---------------- Visualizer ----------------

    private fun requestAudioPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
            == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingPermission = result
        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), 77)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 77) {
            val ok = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermission?.success(ok)
            pendingPermission = null
        }
    }

    private fun startVisualizer(sessionId: Int): Boolean {
        stopVisualizer()
        return try {
            val v = Visualizer(sessionId)
            v.captureSize = Visualizer.getCaptureSizeRange()[0]
            v.setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                override fun onWaveFormDataCapture(
                    vis: Visualizer?, waveform: ByteArray?, samplingRate: Int
                ) {
                    if (waveform == null) return
                    vizSink?.success(waveform.map { (it.toInt() and 0xFF) })
                }

                override fun onFftDataCapture(
                    vis: Visualizer?, fft: ByteArray?, samplingRate: Int
                ) {
                }
            }, Visualizer.getMaxCaptureRate() / 2, true, false)
            v.enabled = true
            visualizer = v
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun stopVisualizer() {
        try {
            visualizer?.enabled = false
            visualizer?.release()
        } catch (_: Exception) {
        }
        visualizer = null
    }

    override fun onDestroy() {
        stopVisualizer()
        super.onDestroy()
    }
}

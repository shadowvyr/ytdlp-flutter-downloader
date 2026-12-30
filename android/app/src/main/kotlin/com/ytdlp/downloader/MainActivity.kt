package com.ytdlp.downloader

import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.ytdlp.downloader/engine"
    private val progressChannelName = "com.ytdlp.downloader/progress"

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var isEngineInitialized = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, progressChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getVersion" -> {
                        executor.execute {
                            try {
                                ensureInitialized()
                                val version = YoutubeDL.getInstance().version(applicationContext)
                                    ?: "yt-dlp-android"
                                mainHandler.post { result.success(version) }
                            } catch (e: Exception) {
                                mainHandler.post { result.success(null) }
                            }
                        }
                    }

                    "updateYoutubeDL" -> {
                        executor.execute {
                            try {
                                ensureInitialized()
                                val status = YoutubeDL.getInstance().updateYoutubeDL(applicationContext)
                                mainHandler.post { result.success(status?.name ?: "UP_TO_DATE") }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("UPDATE_ERROR", e.message, null)
                                }
                            }
                        }
                    }

                    "getInfo" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("INVALID_URL", "الرابط فارغ أو غير صالح", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                ensureInitialized()
                                val request = YoutubeDLRequest(url)
                                request.addOption("-J")
                                request.addOption("--no-playlist")
                                request.addOption("--no-warnings")
                                val response = YoutubeDL.getInstance().execute(request)
                                mainHandler.post { result.success(response.out) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("INFO_ERROR", e.message ?: "تعذر جلب معلومات الرابط", null)
                                }
                            }
                        }
                    }

                    "download" -> {
                        val taskId = call.argument<String>("taskId") ?: ""
                        val url = call.argument<String>("url") ?: ""
                        val format = call.argument<String>("format") ?: "best"
                        val outputDir = call.argument<String>("outputDir") ?: ""
                        val isAudioOnly = call.argument<Boolean>("isAudioOnly") ?: false
                        val extension = call.argument<String>("extension") ?: "mp4"

                        executor.execute {
                            try {
                                ensureInitialized()
                                val dir = File(outputDir)
                                if (!dir.exists()) {
                                    dir.mkdirs()
                                }

                                val request = YoutubeDLRequest(url)
                                request.addOption("--no-playlist")
                                request.addOption("--no-mtime")
                                request.addOption("--newline")
                                request.addOption("-f", format)
                                request.addOption("-o", "$outputDir/%(title).80s [%(id)s].%(ext)s")

                                if (isAudioOnly && (extension == "mp3" || extension == "m4a")) {
                                    request.addOption("-x")
                                    request.addOption("--audio-format", extension)
                                }

                                var lastPath: String? = null
                                YoutubeDL.getInstance().execute(request, taskId) { progress, _, line ->
                                    val safeLine = line ?: ""
                                    if (safeLine.contains("Destination:")) {
                                        lastPath = safeLine.substringAfter("Destination:").trim()
                                    } else if (safeLine.contains("has already been downloaded")) {
                                        lastPath = safeLine
                                            .substringAfter("[download]")
                                            .substringBefore("has already been downloaded")
                                            .trim()
                                    }
                                    mainHandler.post {
                                        eventSink?.success(
                                            mapOf(
                                                "taskId" to taskId,
                                                "progress" to progress.toDouble(),
                                                "line" to safeLine
                                            )
                                        )
                                    }
                                }

                                mainHandler.post { result.success(lastPath) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("DOWNLOAD_ERROR", e.message ?: "فشل التنزيل", null)
                                }
                            }
                        }
                    }

                    "cancel" -> {
                        val taskId = call.argument<String>("taskId") ?: ""
                        try {
                            YoutubeDL.getInstance().destroyProcessById(taskId)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Synchronized
    private fun ensureInitialized() {
        if (!isEngineInitialized) {
            YoutubeDL.getInstance().init(applicationContext)
            try {
                FFmpeg.getInstance().init(applicationContext)
            } catch (_: Exception) {
            }
            isEngineInitialized = true
        }
    }
}

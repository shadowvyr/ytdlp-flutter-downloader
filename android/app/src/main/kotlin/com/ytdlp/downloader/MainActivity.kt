package com.ytdlp.downloader

import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.lang.reflect.InvocationTargetException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.ytdlp.downloader/engine"
    private val progressChannelName = "com.ytdlp.downloader/progress"
    private val shareChannelName = "com.ytdlp.downloader/share"

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var progressSink: EventChannel.EventSink? = null
    private var shareSink: EventChannel.EventSink? = null
    private var pendingSharedText: String? = null

    private val canceledTasks = ConcurrentHashMap.newKeySet<String>()
    private val activeTasks = ConcurrentHashMap.newKeySet<String>()
    private val attemptedAutoUpdate = AtomicBoolean(false)

    @Volatile
    private var isEngineInitialized = false

    @Volatile
    private var isFfmpegInitialized = false

    @Volatile
    private var ffmpegError: String? = null

    @Volatile
    private var isDestroyed = false

    companion object {
        private val SAFE_FORMAT_REGEX = Regex("^[a-zA-Z0-9_\\-+=\\[\\]<>./(),:]+$")
        private val ALLOWED_AUDIO_EXTENSIONS = setOf("mp3", "m4a")
        private val FALLBACK_MEDIA_EXTENSIONS = listOf("mp4", "mkv", "webm", "m4a", "mp3", "opus")

        private val MERGER_REGEX = Regex("\\[Merger\\] Merging formats into \"(.+)\"")
        private val MOVE_FILES_REGEX = Regex("\\[MoveFiles\\] Moving file \".+\" to \"(.+)\"")
        private val EXTRACT_AUDIO_REGEX = Regex("\\[ExtractAudio\\] Destination:\\s*(.+)")
        private val VIDEO_CONVERT_REGEX = Regex("\\[VideoConvertor\\] Destination:\\s*(.+)")
        private val DOWNLOAD_DEST_REGEX = Regex("\\[download\\] Destination:\\s*(.+)")
        private val ALREADY_REGEX = Regex("\\[download\\]\\s+(.+?)\\s+has already been downloaded")
        private val TEMP_FORMAT_SUFFIX_REGEX = Regex("\\.f\\d+$")
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent)
    }

    override fun onDestroy() {
        isDestroyed = true
        progressSink = null
        shareSink = null
        executor.shutdown()
        super.onDestroy()
    }

    private fun handleShareIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.action != Intent.ACTION_SEND) return
        if (intent.type?.startsWith("text/") != true) return
        val shared = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim() ?: return
        if (shared.isEmpty()) return

        val sink = shareSink
        if (sink != null && !isDestroyed) {
            mainHandler.post {
                if (!isDestroyed) {
                    try {
                        sink.success(shared)
                    } catch (_: Throwable) {
                        pendingSharedText = shared
                    }
                }
            }
        } else {
            pendingSharedText = shared
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, progressChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    progressSink = events
                }

                override fun onCancel(arguments: Any?) {
                    progressSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    shareSink = events
                }

                override fun onCancel(arguments: Any?) {
                    shareSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeInitialSharedText" -> {
                        val text = pendingSharedText
                        pendingSharedText = null
                        result.success(text)
                    }

                    "getVersion" -> {
                        executor.execute {
                            try {
                                ensureInitialized()
                                val version = YoutubeDL.getInstance()
                                    .version(applicationContext)
                                    ?.trim()
                                    ?.takeIf { it.isNotEmpty() }
                                safeSuccess(result, version)
                            } catch (_: Throwable) {
                                safeSuccess(result, null)
                            }
                        }
                    }

                    "getEngineStatus" -> {
                        executor.execute {
                            try {
                                ensureInitialized()
                                val version = YoutubeDL.getInstance()
                                    .version(applicationContext)
                                    ?.trim()
                                    ?.takeIf { it.isNotEmpty() }
                                safeSuccess(
                                    result,
                                    mapOf(
                                        "available" to true,
                                        "version" to version,
                                        "hasFfmpeg" to isFfmpegInitialized,
                                        "ffmpegError" to ffmpegError,
                                        "error" to null
                                    )
                                )
                            } catch (e: Throwable) {
                                safeSuccess(
                                    result,
                                    mapOf(
                                        "available" to false,
                                        "version" to null,
                                        "hasFfmpeg" to false,
                                        "ffmpegError" to ffmpegError,
                                        "error" to (e.message ?: "init_failed")
                                    )
                                )
                            }
                        }
                    }

                    "updateYoutubeDL" -> {
                        executor.execute {
                            try {
                                ensureInitialized()
                                val status = YoutubeDL.getInstance().updateYoutubeDL(applicationContext)
                                safeSuccess(result, status?.name ?: "UP_TO_DATE")
                            } catch (e: Throwable) {
                                safeError(result, "UPDATE_ERROR", e.message ?: "تعذّر تحديث المحرك")
                            }
                        }
                    }

                    "getInfo" -> {
                        val url = call.argument<String>("url")?.trim() ?: ""
                        if (!isValidMediaUrl(url)) {
                            result.error("INVALID_URL", "الرابط فارغ أو غير صالح", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                ensureInitialized()
                                val output = executeInfoWithAutoRecovery(url)
                                safeSuccess(result, output)
                            } catch (e: Throwable) {
                                safeError(
                                    result,
                                    "INFO_ERROR",
                                    e.message ?: "تعذر جلب معلومات الرابط"
                                )
                            }
                        }
                    }

                    "download" -> {
                        val taskId = call.argument<String>("taskId")?.trim() ?: ""
                        val url = call.argument<String>("url")?.trim() ?: ""
                        val format = call.argument<String>("format")?.trim() ?: "best"
                        val outputDir = call.argument<String>("outputDir")?.trim() ?: ""
                        val isAudioOnly = call.argument<Boolean>("isAudioOnly") ?: false
                        val extension = call.argument<String>("extension")?.trim()?.lowercase() ?: "mp4"

                        if (taskId.isEmpty() || !isValidMediaUrl(url)) {
                            result.error("INVALID_ARGS", "بيانات التنزيل غير صالحة", null)
                            return@setMethodCallHandler
                        }
                        if (!isSafeFormatSelector(format)) {
                            result.error("INVALID_FORMAT", "صيغة الجودة غير صالحة", null)
                            return@setMethodCallHandler
                        }
                        val safeDir = resolveAllowedOutputDir(outputDir)
                        if (safeDir == null) {
                            result.error("INVALID_DIR", "مجلد الحفظ غير مسموح به", null)
                            return@setMethodCallHandler
                        }
                        if (!activeTasks.add(taskId)) {
                            result.error("DUPLICATE_TASK", "المهمة قيد التنزيل بالفعل", null)
                            return@setMethodCallHandler
                        }

                        executor.execute {
                            try {
                                ensureInitialized()
                                if (!safeDir.exists()) {
                                    safeDir.mkdirs()
                                }

                                val finalPath = executeDownloadWithAutoRecovery(
                                    taskId = taskId,
                                    url = url,
                                    format = format,
                                    outputDir = safeDir,
                                    isAudioOnly = isAudioOnly,
                                    extension = extension
                                )

                                if (canceledTasks.remove(taskId)) {
                                    safeError(result, "CANCELED", "تم إلغاء التنزيل")
                                    return@execute
                                }

                                val resolvedPath = resolveFinalOutputFile(finalPath, safeDir)
                                if (resolvedPath != null && File(resolvedPath).exists()) {
                                    scanMediaFile(resolvedPath)
                                }

                                safeSuccess(result, resolvedPath)
                            } catch (e: Throwable) {
                                val wasCanceled = canceledTasks.remove(taskId) ||
                                    e.javaClass.simpleName.contains("Canceled", ignoreCase = true)
                                if (wasCanceled) {
                                    safeError(result, "CANCELED", "تم إلغاء التنزيل")
                                } else {
                                    safeError(
                                        result,
                                        "DOWNLOAD_ERROR",
                                        e.message ?: "فشل التنزيل"
                                    )
                                }
                            } finally {
                                canceledTasks.remove(taskId)
                                activeTasks.remove(taskId)
                            }
                        }
                    }

                    "cancel" -> {
                        val taskId = call.argument<String>("taskId")?.trim() ?: ""
                        if (taskId.isEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        canceledTasks.add(taskId)
                        try {
                            YoutubeDL.getInstance().destroyProcessById(taskId)
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun executeInfoWithAutoRecovery(url: String): String {
        return try {
            runInfoRequest(url)
        } catch (e: Throwable) {
            if (isJsRuntimeOptionError(e.message) && attemptedAutoUpdate.compareAndSet(false, true)) {
                try {
                    YoutubeDL.getInstance().updateYoutubeDL(applicationContext)
                } catch (_: Throwable) {
                    throw e
                }
                runInfoRequest(url)
            } else {
                throw e
            }
        }
    }

    private fun runInfoRequest(url: String): String {
        val request = YoutubeDLRequest(url)
        request.addOption("-J")
        request.addOption("--no-playlist")
        request.addOption("--no-warnings")
        request.addOption("--no-color")
        request.addOption("--no-progress")
        request.addOption("--socket-timeout", "20")
        val response = YoutubeDL.getInstance().execute(request)
        return response.out
    }

    private fun executeDownloadWithAutoRecovery(
        taskId: String,
        url: String,
        format: String,
        outputDir: File,
        isAudioOnly: Boolean,
        extension: String
    ): String? {
        return try {
            runDownloadRequest(taskId, url, format, outputDir, isAudioOnly, extension)
        } catch (e: Throwable) {
            val wasCanceled = canceledTasks.contains(taskId)
            if (!wasCanceled &&
                isJsRuntimeOptionError(e.message) &&
                attemptedAutoUpdate.compareAndSet(false, true)
            ) {
                try {
                    YoutubeDL.getInstance().updateYoutubeDL(applicationContext)
                } catch (_: Throwable) {
                    throw e
                }
                runDownloadRequest(taskId, url, format, outputDir, isAudioOnly, extension)
            } else {
                throw e
            }
        }
    }

    private fun runDownloadRequest(
        taskId: String,
        url: String,
        format: String,
        outputDir: File,
        isAudioOnly: Boolean,
        extension: String
    ): String? {
        val effectiveFormat = if (!isFfmpegInitialized && format.contains("+")) {
            format.split("/")
                .filter { !it.contains("+") }
                .joinToString("/")
                .ifBlank {
                    if (isAudioOnly) "bestaudio[ext=m4a]/bestaudio/best"
                    else "best[ext=mp4]/best"
                }
        } else {
            format
        }

        val request = YoutubeDLRequest(url)
        request.addOption("--no-playlist")
        request.addOption("--no-mtime")
        request.addOption("--no-color")
        request.addOption("--newline")
        request.addOption("--continue")
        request.addOption("--windows-filenames")
        request.addOption("--retries", "3")
        request.addOption("--fragment-retries", "3")
        request.addOption("--socket-timeout", "20")
        request.addOption("-f", effectiveFormat)
        request.addOption("-o", "${outputDir.absolutePath}/%(title).80s [%(id)s].%(ext)s")

        if (isFfmpegInitialized && isAudioOnly && ALLOWED_AUDIO_EXTENSIONS.contains(extension)) {
            request.addOption("-x")
            request.addOption("--audio-format", extension)
        }

        val lastPath = AtomicReference<String?>(null)
        YoutubeDL.getInstance().execute(request, taskId) { progress, etaInSeconds, line ->
            val parsed = parseDestinationPath(line)
            if (!parsed.isNullOrBlank()) {
                lastPath.set(parsed)
            }
            sendProgress(taskId, progress.toDouble(), etaInSeconds, line)
        }
        return lastPath.get()
    }

    private fun parseDestinationPath(line: String): String? {
        return MERGER_REGEX.find(line)?.groupValues?.getOrNull(1)?.trim()
            ?: MOVE_FILES_REGEX.find(line)?.groupValues?.getOrNull(1)?.trim()
            ?: EXTRACT_AUDIO_REGEX.find(line)?.groupValues?.getOrNull(1)?.trim()
            ?: VIDEO_CONVERT_REGEX.find(line)?.groupValues?.getOrNull(1)?.trim()
            ?: DOWNLOAD_DEST_REGEX.find(line)?.groupValues?.getOrNull(1)?.trim()
            ?: ALREADY_REGEX.find(line)?.groupValues?.getOrNull(1)?.trim()
    }

    private fun resolveFinalOutputFile(candidatePath: String?, outputDir: File): String? {
        if (candidatePath.isNullOrBlank()) return null
        val candidate = File(candidatePath)
        if (candidate.exists()) return candidate.absolutePath

        // After merging/converting, the temporary stream extension may no longer exist.
        val parent = candidate.parentFile ?: outputDir
        val baseName = candidate.nameWithoutExtension
            .replace(TEMP_FORMAT_SUFFIX_REGEX, "")
        if (baseName.isNotEmpty() && parent.exists()) {
            for (ext in FALLBACK_MEDIA_EXTENSIONS) {
                val alt = File(parent, "$baseName.$ext")
                if (alt.exists()) return alt.absolutePath
            }
        }
        return candidatePath
    }

    private fun scanMediaFile(path: String) {
        try {
            MediaScannerConnection.scanFile(applicationContext, arrayOf(path), null, null)
        } catch (_: Throwable) {
        }
    }

    private fun sendProgress(taskId: String, progress: Double, etaSeconds: Long, line: String) {
        val sink = progressSink ?: return
        if (isDestroyed) return
        mainHandler.post {
            if (!isDestroyed) {
                try {
                    sink.success(
                        mapOf(
                            "taskId" to taskId,
                            "progress" to progress,
                            "etaSeconds" to etaSeconds,
                            "line" to line
                        )
                    )
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun safeSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post {
            if (!isDestroyed) {
                try {
                    result.success(value)
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun safeError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post {
            if (!isDestroyed) {
                try {
                    result.error(code, message, null)
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun isJsRuntimeOptionError(message: String?): Boolean {
        return message?.contains("no such option: --js-runtimes", ignoreCase = true) == true
    }

    private fun isValidMediaUrl(raw: String): Boolean {
        if (raw.isBlank() || raw.length > 2048 || raw.startsWith("-")) return false
        if (raw.any { it.isWhitespace() || it.code < 0x20 || it.code == 0x7F }) return false
        return try {
            val uri = Uri.parse(raw)
            val scheme = uri.scheme?.lowercase()
            (scheme == "http" || scheme == "https") && !uri.host.isNullOrBlank()
        } catch (_: Throwable) {
            false
        }
    }

    private fun isSafeFormatSelector(format: String): Boolean {
        if (format.isBlank() || format.length > 256 || format.startsWith("-")) return false
        return SAFE_FORMAT_REGEX.matches(format)
    }

    private fun resolveAllowedOutputDir(rawDir: String): File? {
        if (rawDir.isBlank() || rawDir.contains('\u0000') || rawDir.contains("..")) {
            return null
        }
        return try {
            val target = File(rawDir).canonicalFile
            val targetPath = target.path
            val allowedRoots = listOfNotNull(
                filesDir.canonicalPath,
                cacheDir.canonicalPath,
                getExternalFilesDir(null)?.canonicalPath,
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)?.canonicalPath
            )
            val allowed = allowedRoots.any { root ->
                targetPath == root || targetPath.startsWith("$root${File.separator}")
            }
            if (allowed) target else null
        } catch (_: Throwable) {
            null
        }
    }

    @Synchronized
    private fun ensureInitialized() {
        if (!isEngineInitialized) {
            YoutubeDL.getInstance().init(applicationContext)
            isFfmpegInitialized = initFfmpegIfAvailable()
            isEngineInitialized = true
        }
    }

    private fun initFfmpegIfAvailable(): Boolean {
        return try {
            val ffmpegClass = Class.forName("com.yausername.ffmpeg.FFmpeg")
            val instance = try {
                ffmpegClass.getMethod("getInstance").invoke(null)
            } catch (_: NoSuchMethodException) {
                ffmpegClass.getField("INSTANCE").get(null)
            }
            ffmpegClass.getMethod("init", Context::class.java)
                .invoke(instance, applicationContext)
            ffmpegError = null
            true
        } catch (t: Throwable) {
            ffmpegError = buildFfmpegDiagnostics(t)
            false
        }
    }

    private fun buildFfmpegDiagnostics(t: Throwable): String {
        val errorChain = formatThrowableChain(t)
        val nativeInfo = try {
            val dir = File(applicationInfo.nativeLibraryDir)
            val allFiles = dir.list()?.sorted() ?: emptyList()
            val ffmpegFiles = allFiles.filter { it.contains("ffmpeg", ignoreCase = true) }
            if (ffmpegFiles.isEmpty()) {
                "nativeLibDir(${dir.name}, total=${allFiles.size}): none matching ffmpeg"
            } else {
                "nativeLibDir(${dir.name}): ${ffmpegFiles.joinToString(", ")}"
            }
        } catch (e: Throwable) {
            "nativeLibDir check failed: ${e.javaClass.simpleName}"
        }
        val abis = "ABIs: ${Build.SUPPORTED_ABIS.joinToString(", ")}"
        return "$errorChain\n$nativeInfo\n$abis"
    }

    private fun formatThrowableChain(t: Throwable): String {
        val parts = mutableListOf<String>()
        var current: Throwable? = t
        var depth = 0
        while (current != null && depth < 4) {
            val next = if (current is InvocationTargetException && current.targetException != null) {
                current.targetException
            } else {
                current.cause
            }
            val msg = current.message?.trim()?.takeIf { it.isNotEmpty() }
            val entry = if (msg != null) {
                "${current.javaClass.name}: $msg"
            } else {
                current.javaClass.name
            }
            parts.add(entry)
            current = if (next !== current) next else null
            depth++
        }
        return parts.joinToString("\n-> ")
    }
}

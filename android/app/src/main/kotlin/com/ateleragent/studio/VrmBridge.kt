package com.ateleragent.studio

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileInputStream
import java.net.URLDecoder

/**
 * Offline Three.js + @pixiv/three-vrm bridge hosted in a transparent Android WebView.
 *
 * Unlike Spine36Bridge (which passes small assets in memory), VRM files are often
 * 15-80 MB, so this bridge streams files directly from the validated `imported_vrm`
 * directory via FileInputStream inside shouldInterceptRequest.
 */
class VrmBridge(private val activity: Activity, engine: FlutterEngine) {
    private val messenger = engine.dartExecutor.binaryMessenger

    init {
        engine.platformViewsController.registry.registerViewFactory(
            "agentatelier/vrm",
            object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, id: Int, args: Any?): PlatformView {
                    return VrmSurface(context, args, messenger, id)
                }
            },
        )
    }

    fun dispose() {
        // Individual PlatformView instances are disposed by FlutterEngine.
    }
}

private class VrmSurface(
    private val context: Context,
    arguments: Any?,
    messenger: BinaryMessenger,
    id: Int,
) : PlatformView {
    private val main = Handler(Looper.getMainLooper())
    private val webView = WebView(context)
    private val channel = MethodChannel(messenger, "agentatelier/vrm/$id")
    private val origin = "https://vrm.local/"

    private var disposed = false
    private var ready = false
    private var pageLoaded = false
    private var reportedFailure = false
    private var pendingPerformance: String? = null
    private var pendingCamera: Pair<String, Boolean>? = null

    private val modelDir: File
    private val modelFileName: String
    private val manifestFileName: String
    private val timeout = Runnable { report("error", "VRM model loading timed out") }

    init {
        val params = arguments as? Map<*, *> ?: error("Missing VRM creation params")
        val rawDir = (params["modelDirectory"] as? String)?.trim().orEmpty()
        modelFileName = (params["modelFileName"] as? String)?.trim().orEmpty()
        manifestFileName = (params["manifestFileName"] as? String)?.trim().orEmpty()
        require(rawDir.isNotEmpty() && modelFileName.isNotEmpty()) {
            "Missing VRM modelDirectory or modelFileName"
        }

        val allowedRoot = File(context.filesDir, "imported_vrm").canonicalFile
        val resolvedDir = File(rawDir).canonicalFile
        val allowedPrefix = allowedRoot.path + File.separator
        require(resolvedDir.path.startsWith(allowedPrefix) && resolvedDir.isDirectory) {
            "VRM model directory is outside imported_vrm sandbox"
        }
        modelDir = resolvedDir

        webView.setBackgroundColor(Color.TRANSPARENT)
        webView.setLayerType(View.LAYER_TYPE_HARDWARE, null)
        webView.settings.apply {
            javaScriptEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            domStorageEnabled = false
            blockNetworkLoads = true
            mediaPlaybackRequiresUserGesture = true
        }
        webView.isVerticalScrollBarEnabled = false
        webView.isHorizontalScrollBarEnabled = false

        webView.addJavascriptInterface(
            object {
                @JavascriptInterface
                fun postMessage(message: String) {
                    main.post {
                        if (disposed) return@post
                        try {
                            val event = JSONObject(message)
                            when (event.getString("type")) {
                                "ready" -> {
                                    val payload = event.optJSONObject("value")
                                    val expressions = mutableListOf<String>()
                                    val actions = mutableListOf<String>()
                                    payload?.optJSONArray("expressions")?.let { arr ->
                                        for (i in 0 until arr.length()) {
                                            expressions.add(arr.getString(i))
                                        }
                                    }
                                    payload?.optJSONArray("actions")?.let { arr ->
                                        for (i in 0 until arr.length()) {
                                            actions.add(arr.getString(i))
                                        }
                                    }
                                    report(
                                        "ready",
                                        mapOf(
                                            "expressions" to expressions,
                                            "actions" to actions,
                                        ),
                                    )
                                }
                                "error" -> report(
                                    "error",
                                    event.optString("value", "VRM runtime failed"),
                                )
                            }
                        } catch (_: Exception) {
                            report("error", "Invalid VRM runtime response")
                        }
                    }
                }
            },
            "VrmHost",
        )

        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(
                view: WebView,
                request: WebResourceRequest,
            ) = true

            override fun onPageFinished(view: WebView, url: String) {
                if (disposed || pageLoaded) return
                pageLoaded = true
                val encodedModel = encodePathSegments(modelFileName)
                val encodedManifest = if (manifestFileName.isNotEmpty()) {
                    encodePathSegments(manifestFileName)
                } else {
                    "vrm_manifest.json"
                }
                val bootConfig = JSONObject().apply {
                    put("modelUrl", "${origin}model/$encodedModel")
                    put("manifestUrl", "${origin}model/$encodedManifest")
                }
                webView.evaluateJavascript("window.vrmPlayer.init($bootConfig)", null)
            }

            override fun shouldInterceptRequest(
                view: WebView,
                request: WebResourceRequest,
            ): WebResourceResponse {
                val uri = request.url
                if (uri.scheme != "https" || uri.host != "vrm.local" || request.method != "GET") {
                    return missing()
                }
                val path = uri.path ?: return missing()
                return when {
                    path == "/index.html" -> assetResponse("vrm_player/index.html", "text/html", "UTF-8")
                    path == "/vrm_bundle.js" -> assetResponse(
                        "vrm_player/vrm_bundle.js",
                        "application/javascript",
                        "UTF-8",
                    )
                    path.startsWith("/model/") -> streamModelFile(path.removePrefix("/model/"))
                    else -> missing()
                }
            }
        }

        channel.setMethodCallHandler { call, result ->
            if (disposed) {
                result.error("vrm_disposed", "VRM view has been disposed", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "performance" -> {
                    val map = call.arguments as? Map<*, *>
                    if (map == null) {
                        result.error("vrm_args", "Invalid performance payload", null)
                    } else {
                        pendingPerformance = JSONObject(map).toString()
                        if (ready) flushPerformance()
                        result.success(null)
                    }
                }
                "camera" -> {
                    val map = call.arguments as? Map<*, *>
                    if (map == null) {
                        result.error("vrm_args", "Invalid camera payload", null)
                    } else {
                        val immediate = map["immediate"] as? Boolean ?: false
                        val payload = JSONObject().apply {
                            put("yaw", (map["yaw"] as? Number)?.toDouble() ?: 0.0)
                            put("pitch", (map["pitch"] as? Number)?.toDouble() ?: 0.0)
                            put("distanceScale", (map["distanceScale"] as? Number)?.toDouble() ?: 1.0)
                            put("panX", (map["panX"] as? Number)?.toDouble() ?: 0.0)
                            put("panY", (map["panY"] as? Number)?.toDouble() ?: 0.0)
                        }.toString()
                        pendingCamera = payload to immediate
                        if (ready) flushCamera()
                        result.success(null)
                    }
                }
                "resetCamera" -> {
                    pendingCamera = null
                    if (ready) {
                        webView.evaluateJavascript("window.vrmPlayer.resetCamera()", null)
                    }
                    result.success(null)
                }
                "lookAt" -> {
                    val map = call.arguments as? Map<*, *>
                    val nx = (map?.get("x") as? Number)?.toDouble() ?: 0.5
                    val ny = (map?.get("y") as? Number)?.toDouble() ?: 0.5
                    if (ready) {
                        webView.evaluateJavascript("window.vrmPlayer.lookAt($nx, $ny)", null)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        main.postDelayed(timeout, 30_000)
        webView.loadUrl("${origin}index.html")
    }

    private fun encodePathSegments(relPath: String): String =
        relPath.split('/').joinToString("/") { Uri.encode(it) }

    private fun assetResponse(assetPath: String, mime: String, encoding: String?): WebResourceResponse {
        return try {
            WebResourceResponse(mime, encoding, context.assets.open(assetPath))
        } catch (_: Exception) {
            missing()
        }
    }

    private fun streamModelFile(encodedRelative: String): WebResourceResponse {
        return try {
            val decoded = URLDecoder.decode(encodedRelative, "UTF-8")
            val candidate = File(modelDir, decoded).canonicalFile
            val dirPrefix = modelDir.path + File.separator
            if (!candidate.path.startsWith(dirPrefix) || !candidate.isFile) {
                return missing()
            }
            val lower = candidate.name.lowercase()
            val mime = when {
                lower.endsWith(".json") -> "application/json"
                lower.endsWith(".png") -> "image/png"
                lower.endsWith(".jpg") || lower.endsWith(".jpeg") -> "image/jpeg"
                lower.endsWith(".webp") -> "image/webp"
                else -> "application/octet-stream"
            }
            val encoding = if (mime == "application/json") "UTF-8" else null
            WebResourceResponse(mime, encoding, FileInputStream(candidate))
        } catch (_: Exception) {
            missing()
        }
    }

    private fun missing() = WebResourceResponse(
        "text/plain",
        "UTF-8",
        404,
        "Not Found",
        emptyMap(),
        ByteArrayInputStream(byteArrayOf()),
    )

    private fun flushPerformance() {
        pendingPerformance?.let {
            webView.evaluateJavascript("window.vrmPlayer.update($it)", null)
        }
    }

    private fun flushCamera() {
        pendingCamera?.let { (json, immediate) ->
            webView.evaluateJavascript("window.vrmPlayer.setCamera($json, $immediate)", null)
        }
    }

    private fun report(type: String, value: Any) {
        if (disposed || reportedFailure) return
        main.removeCallbacks(timeout)
        if (type == "ready") {
            ready = true
            flushCamera()
            flushPerformance()
        } else {
            reportedFailure = true
        }
        channel.invokeMethod(type, value)
    }

    override fun getView(): View = webView

    override fun dispose() {
        if (disposed) return
        disposed = true
        main.removeCallbacks(timeout)
        channel.setMethodCallHandler(null)
        webView.stopLoading()
        webView.removeJavascriptInterface("VrmHost")
        webView.destroy()
    }
}

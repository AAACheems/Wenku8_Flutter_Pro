package org.mewx.wenku8_flutter

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.CookieManager
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONArray
import java.io.IOException
import java.net.SocketTimeoutException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/**
 * Fetches server-rendered website pages through Android's platform WebView engine
 * when direct HttpURLConnection requests are rejected by TLS/HTTP2 fingerprinting.
 */
internal class WenkuWebViewFetcher(private val context: Context) {
    data class FetchReply(val html: String, val finalUrl: String, val cookieHeader: String)

    @SuppressLint("SetJavaScriptEnabled")
    fun fetch(url: String, userAgent: String, timeoutMs: Long = 20_000L): FetchReply {
        val mainHandler = Handler(Looper.getMainLooper())
        val latch = CountDownLatch(1)
        val finished = AtomicBoolean(false)
        val resultRef = AtomicReference<FetchReply?>()
        val errorRef = AtomicReference<Throwable?>()
        val webViewRef = AtomicReference<WebView?>()

        fun cleanup(view: WebView?) {
            if (view == null) return
            runCatching {
                view.stopLoading()
                view.destroy()
            }
            webViewRef.compareAndSet(view, null)
        }

        fun complete(reply: FetchReply?, error: Throwable?, view: WebView?) {
            if (!finished.compareAndSet(false, true)) return
            resultRef.set(reply)
            errorRef.set(error)
            cleanup(view)
            latch.countDown()
        }

        mainHandler.post {
            try {
                val webView = WebView(context.applicationContext)
                webViewRef.set(webView)
                val cookies = CookieManager.getInstance()
                cookies.setAcceptCookie(true)
                cookies.setAcceptThirdPartyCookies(webView, true)

                webView.settings.apply {
                    javaScriptEnabled = true
                    domStorageEnabled = true
                    cacheMode = WebSettings.LOAD_DEFAULT
                    userAgentString = userAgent
                }

                webView.webViewClient = object : WebViewClient() {
                    override fun onPageFinished(view: WebView?, finishedUrl: String?) {
                        if (finished.get() || finishedUrl == null || finishedUrl == "about:blank") return
                        val active = view ?: return
                        active.evaluateJavascript(
                            "(function(){try{return document.documentElement?document.documentElement.outerHTML:'';}catch(e){return '';}})()",
                        ) { raw ->
                            if (finished.get()) return@evaluateJavascript
                            val html = decodeJsString(raw)
                            cookies.flush()
                            val header = cookies.getCookie(finishedUrl)
                                ?: cookies.getCookie(url)
                                ?: ""
                            complete(
                                FetchReply(html = html, finalUrl = finishedUrl, cookieHeader = header),
                                null,
                                active,
                            )
                        }
                    }

                    override fun onReceivedError(
                        view: WebView?,
                        request: WebResourceRequest?,
                        error: WebResourceError?,
                    ) {
                        super.onReceivedError(view, request, error)
                        if (request?.isForMainFrame == true) {
                            complete(
                                null,
                                IOException("页面加载失败: ${error?.description ?: "未知错误"}"),
                                view,
                            )
                        }
                    }

                    override fun onReceivedHttpError(
                        view: WebView?,
                        request: WebResourceRequest?,
                        errorResponse: WebResourceResponse?,
                    ) {
                        super.onReceivedHttpError(view, request, errorResponse)
                        val status = errorResponse?.statusCode ?: 0
                        // Allow 403 through so onPageFinished captures the challenge HTML and reports WEB_CHALLENGE explicitly.
                        if (request?.isForMainFrame == true && status >= 400 && status != 403) {
                            complete(null, IOException("页面返回 HTTP $status"), view)
                        }
                    }
                }

                webView.loadUrl(url)
            } catch (failure: Throwable) {
                complete(null, failure, webViewRef.get())
            }
        }

        if (!latch.await(timeoutMs, TimeUnit.MILLISECONDS)) {
            if (finished.compareAndSet(false, true)) {
                mainHandler.post { cleanup(webViewRef.get()) }
            }
            throw SocketTimeoutException("页面加载超时")
        }

        errorRef.get()?.let { throw it }
        return resultRef.get() ?: throw IOException("页面内容为空")
    }

    private fun decodeJsString(raw: String?): String {
        if (raw.isNullOrBlank() || raw == "null") return ""
        return try {
            JSONArray("[$raw]").getString(0)
        } catch (_: Exception) {
            ""
        }
    }
}

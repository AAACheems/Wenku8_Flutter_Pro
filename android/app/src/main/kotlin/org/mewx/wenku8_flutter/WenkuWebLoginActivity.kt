package org.mewx.wenku8_flutter

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray

/** Interactive official-site WebView login & verification activity. */
class WenkuWebLoginActivity : Activity() {
    private lateinit var webView: WebView
    private lateinit var titleView: TextView
    private lateinit var lineButton: Button
    private lateinit var progressBar: ProgressBar
    private var currentLine: String = "net"
    private var verifyOnly: Boolean = false
    private var completed = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        currentLine = if (intent.getStringExtra(EXTRA_SITE_LINE)?.lowercase() == "cc") "cc" else "net"
        verifyOnly = intent.getBooleanExtra(EXTRA_VERIFY_ONLY, false)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#141518"))
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
            fitsSystemWindows = true
        }

        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(8), dp(6), dp(8), dp(6))
            setBackgroundColor(Color.parseColor("#1D1F24"))
        }

        val closeButton = barButton("关闭") {
            setResult(RESULT_CANCELED)
            finish()
        }

        titleView = TextView(this).apply {
            text = headerTitle()
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            setPadding(dp(8), 0, dp(8), 0)
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }

        lineButton = barButton(currentLine.uppercase()) {
            currentLine = if (currentLine == "cc") "net" else "cc"
            lineButton.text = currentLine.uppercase()
            titleView.text = headerTitle()
            webView.loadUrl(targetUrl())
        }

        val refreshButton = barButton("刷新") { webView.reload() }
        val doneButton = barButton("已完成") {
            tryCaptureLogin(webView, webView.url, manual = true)
        }

        header.addView(closeButton)
        header.addView(titleView)
        header.addView(lineButton)
        header.addView(refreshButton)
        header.addView(doneButton)

        val hintBanner = TextView(this).apply {
            text = "请在下方完成安全验证与登录，成功后将自动返回；也可点击右上角「已完成」"
            setTextColor(Color.parseColor("#B8BCC6"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            setBackgroundColor(Color.parseColor("#191B20"))
            setPadding(dp(12), dp(6), dp(12), dp(6))
        }

        progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 100
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(3))
        }

        webView = WebView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f,
            )
        }

        configureWebView()
        root.addView(header)
        root.addView(hintBanner)
        root.addView(progressBar)
        root.addView(webView)
        setContentView(root)
        webView.loadUrl(targetUrl())
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun configureWebView() {
        val cookies = CookieManager.getInstance()
        cookies.setAcceptCookie(true)
        cookies.setAcceptThirdPartyCookies(webView, true)

        val passedUa = intent.getStringExtra(EXTRA_USER_AGENT)?.takeIf { it.isNotBlank() }
        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            @Suppress("DEPRECATION")
            databaseEnabled = true
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            useWideViewPort = true
            loadWithOverviewMode = true
            builtInZoomControls = true
            displayZoomControls = false
            userAgentString = passedUa
                ?: (userAgentString ?: WenkuWebCatalogClient.DEFAULT_USER_AGENT).replace("; wv", "")
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                progressBar.progress = newProgress
                progressBar.visibility = if (newProgress >= 100) android.view.View.GONE else android.view.View.VISIBLE
            }
        }

        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                val uri: Uri = request?.url ?: return false
                val scheme = uri.scheme?.lowercase() ?: return false
                return scheme != "http" && scheme != "https"
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                tryCaptureLogin(view, url, manual = false)
            }
        }
    }

    private fun tryCaptureLogin(view: WebView?, url: String?, manual: Boolean) {
        if (completed) return
        if (url == "about:blank") return
        if (!manual && url != null && url.contains("logout.php", ignoreCase = true)) {
            return
        }
        if (isChallengeTitle(view?.title)) {
            if (manual) {
                Toast.makeText(this, "当前仍在安全验证页面，请等待或完成验证后再点「已完成」", Toast.LENGTH_SHORT).show()
            }
            return
        }

        val jar = collectCookies(url)
        if (!jar.hasWebLogin) {
            if (manual) {
                Toast.makeText(this, "尚未检测到官网登录成功，请先在页面内完成登录", Toast.LENGTH_SHORT).show()
            }
            return
        }

        val targetView = view ?: run {
            if (manual) {
                finishWithSession(jar, url)
            }
            return
        }
        targetView.evaluateJavascript(
            "(function(){try{return document.documentElement?document.documentElement.outerHTML:'';}catch(e){return '';}})()",
        ) { raw ->
            if (completed) return@evaluateJavascript
            val html = decodeJsString(raw)
            if (WenkuWebCatalogClient.isCloudflareChallenge(html)) {
                if (manual) {
                    Toast.makeText(this, "当前仍在安全验证页面，请等待或完成验证后再点「已完成」", Toast.LENGTH_SHORT).show()
                }
                return@evaluateJavascript
            }
            if (!manual && html.contains("用户登录") && html.contains("do=submit")) {
                return@evaluateJavascript
            }
            finishWithSession(collectCookies(url), url)
        }
    }

    private fun collectCookies(url: String?): ApiSessionCookies {
        val manager = CookieManager.getInstance()
        manager.flush()
        val primaryHost = "https://www.wenku8.$currentLine/"
        val secondaryHost = "https://www.wenku8.${if (currentLine == "cc") "net" else "cc"}/"
        // Secondary host first, then active line, then current page URL so the freshest tokens win.
        val rawCookies = listOfNotNull(
            manager.getCookie(secondaryHost),
            manager.getCookie(primaryHost),
            url?.let { manager.getCookie(it) },
        ).filter { it.isNotBlank() }

        var jar = ApiSessionCookies.empty()
        for (raw in rawCookies) {
            jar = jar.mergeCookieHeader(raw)
        }
        return jar
    }

    private fun finishWithSession(jar: ApiSessionCookies, url: String?) {
        if (completed || !jar.hasWebLogin) return
        completed = true
        val resolvedLine = when {
            url?.contains("wenku8.cc", ignoreCase = true) == true -> "cc"
            url?.contains("wenku8.net", ignoreCase = true) == true -> "net"
            else -> currentLine
        }
        val result = Intent().apply {
            putExtra(EXTRA_COOKIES, jar.stored())
            putExtra(EXTRA_USER_AGENT, webView.settings.userAgentString)
            putExtra(EXTRA_SITE_LINE, resolvedLine)
        }
        setResult(RESULT_OK, result)
        finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (::webView.isInitialized && webView.canGoBack()) {
            webView.goBack()
        } else {
            setResult(RESULT_CANCELED)
            @Suppress("DEPRECATION")
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        if (::webView.isInitialized) {
            (webView.parent as? ViewGroup)?.removeView(webView)
            webView.stopLoading()
            webView.destroy()
        }
        super.onDestroy()
    }

    private fun barButton(label: String, onClick: () -> Unit): Button = Button(this).apply {
        text = label
        isAllCaps = false
        setTextColor(Color.WHITE)
        setBackgroundColor(Color.parseColor("#2A2D34"))
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
        setPadding(dp(10), dp(4), dp(10), dp(4))
        layoutParams = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply { leftMargin = dp(4) }
        setOnClickListener { onClick() }
    }

    private fun headerTitle(): String =
        "${if (verifyOnly) "官网验证" else "官网登录"} (${currentLine.uppercase()})"

    private fun targetUrl(): String =
        if (verifyOnly) "https://www.wenku8.$currentLine/userdetail.php"
        else "https://www.wenku8.$currentLine/login.php"

    private fun isChallengeTitle(title: String?): Boolean {
        val lower = title?.lowercase().orEmpty()
        if (lower.isEmpty()) return false
        return lower.contains("just a moment") ||
            lower.contains("attention required") ||
            lower.contains("checking your browser") ||
            title?.contains("安全验证") == true ||
            title?.contains("请稍候") == true
    }

    private fun decodeJsString(raw: String?): String {
        if (raw.isNullOrBlank() || raw == "null") return ""
        return try {
            JSONArray("[$raw]").getString(0)
        } catch (_: Exception) {
            ""
        }
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), resources.displayMetrics).toInt()

    companion object {
        const val EXTRA_SITE_LINE = "siteLine"
        const val EXTRA_VERIFY_ONLY = "verifyOnly"
        const val EXTRA_COOKIES = "cookies"
        const val EXTRA_USER_AGENT = "userAgent"
    }
}

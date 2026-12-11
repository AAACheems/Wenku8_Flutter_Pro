package org.mewx.wenku8_flutter

import android.content.Context
import android.graphics.BitmapFactory
import android.util.Base64
import android.webkit.CookieManager
import android.webkit.WebSettings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.mewx.wenku8.api.TokenManager
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.ConnectException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder
import java.net.UnknownHostException
import java.security.MessageDigest
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.zip.GZIPInputStream

/** Bounded I/O workers; guest content requests cannot mutate an account session. */
internal class Wenku8Bridge(context: Context, private val postToMain: (Runnable) -> Unit) : MethodChannel.MethodCallHandler {
    private val appContext = context.applicationContext
    private val webViewFetcher = WenkuWebViewFetcher(appContext)
    private val io = Executors.newFixedThreadPool(4)
    private val accounts = Executors.newSingleThreadExecutor()
    private val imageIo = Executors.newSingleThreadExecutor()
    private val publicGateway = WenkuPublicGateway(context)
    private val store = AccountSessionStore(context)
    private val webStore = AccountSessionStore(context, "web")
    private val keepStore = AccountSessionStore(context, "keep")
    private var webCookie: ApiSessionCookies? = null
    @Volatile private var sessionCookie: ApiSessionCookies? = null
    @Volatile private var sessionLoaded = false
    @Volatile private var sessionRevision = 0
    @Volatile private var siteLine: String = "net"
    @Volatile private var webUserAgent: String = WenkuWebCatalogClient.DEFAULT_USER_AGENT
    @Volatile private var keepEnabled: Boolean = false
    private val bookcaseDelIds = LinkedHashMap<Int, Int>()
    private val images = File(context.filesDir, "wenku8-illustrations-v1")
    private val imageLock = Any()

    private data class Response(val bytes: ByteArray, val cookies: List<String>)
    private class RelayHttpException(val status: Int) : IOException("Relay HTTP $status")

    private fun webClient(line: String = siteLine): WenkuWebCatalogClient =
        WenkuWebCatalogClient(
            origin = WenkuWebCatalogClient.originFor(line),
            userAgent = webUserAgent,
            browserFetch = { targetUrl, ua ->
                val reply = webViewFetcher.fetch(targetUrl.toString(), ua)
                var next = webCookie ?: ApiSessionCookies.empty()
                if (reply.cookieHeader.isNotBlank()) {
                    next = next.mergeCookieHeader(reply.cookieHeader)
                    if (next != webCookie && next.hasWebLogin) {
                        webCookie = next
                        runCatching { webStore.write(next.stored()) }
                    }
                }
                WenkuWebCatalogClient.Page(reply.html, next)
            },
        )

    private fun ensureSessionLoaded() {
        if (sessionLoaded) return
        sessionCookie = store.read()?.let { ApiSessionCookies.fromStored(it) }
        webCookie = webStore.read()?.let { ApiSessionCookies.fromStored(it, requireSession = false) }
        siteLine = if (webStore.readMeta("line")?.lowercase() == "cc") "cc" else "net"
        webUserAgent = webStore.readMeta("ua")?.takeIf { it.isNotBlank() }
            ?: runCatching { WebSettings.getDefaultUserAgent(appContext).replace("; wv", "") }
                .getOrDefault(WenkuWebCatalogClient.DEFAULT_USER_AGENT)
        keepEnabled = keepStore.readMeta("enabled") == "1"
        sessionLoaded = true
    }

    private fun hasActiveSession(): Boolean =
        sessionCookie?.hasSession == true || webCookie?.hasWebLogin == true

    fun currentSiteLine(): String = siteLine
    fun currentUserAgent(): String = webUserAgent

    fun acceptWebSession(
        cookieStored: String,
        userAgent: String?,
        line: String?,
        callback: (Boolean) -> Unit,
    ) {
        accounts.execute {
            val ok = try {
                ensureSessionLoaded()
                val cookie = ApiSessionCookies.fromStored(cookieStored, requireSession = false)
                if (!cookie.hasWebLogin) {
                    false
                } else {
                    val resolvedLine = if (line?.lowercase() == "cc") "cc" else "net"
                    val resolvedUa = userAgent?.takeIf { it.isNotBlank() }
                        ?: WenkuWebCatalogClient.DEFAULT_USER_AGENT
                    webStore.write(cookie.stored())
                    webStore.writeMeta("line", resolvedLine)
                    webStore.writeMeta("ua", resolvedUa)
                    webCookie = cookie
                    siteLine = resolvedLine
                    webUserAgent = resolvedUa
                    bookcaseDelIds.clear()
                    sessionRevision++
                    true
                }
            } catch (_: Exception) {
                false
            }
            postToMain(Runnable { callback(ok) })
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "updatePriority") {
            publicGateway.updatePriority = call.argument<Boolean>("enabled") == true
            result.success(null)
            return
        }
        val supported = setOf(
            "request", "cover", "requestBytes", "accountRequest", "accountAvatar",
            "login", "hasSession", "clearSession", "illustration", "clearIllustrations",
            "encodeReview", "webLogin", "publicationPage",
            "sessionInfo", "getSiteLine", "setSiteLine", "testConnection",
            "getKeepLogin", "setKeepLogin",
        )
        if (call.method !in supported) {
            result.notImplemented()
            return
        }
        val account = call.method in setOf(
            "accountRequest", "login", "hasSession", "clearSession", "webLogin",
            "publicationPage", "sessionInfo", "getSiteLine", "setSiteLine",
            "testConnection", "getKeepLogin", "setKeepLogin",
        )
        val queuedRevision = sessionRevision
        (if (account) accounts else if (call.method in setOf("illustration", "clearIllustrations", "accountAvatar")) imageIo else io).execute {
            try {
                if (account) ensureSessionLoaded()
                val response: Any? = when (call.method) {
                    "hasSession" -> {
                        if (!hasActiveSession() && keepEnabled) {
                            tryReconnectWithKeepCredentials()
                        }
                        hasActiveSession()
                    }
                    "sessionInfo" -> mapOf(
                        "hasSession" to hasActiveSession(),
                        "sessionKind" to when {
                            sessionCookie?.hasSession == true && webCookie?.hasWebLogin == true -> "both"
                            sessionCookie?.hasSession == true -> "relay"
                            webCookie?.hasWebLogin == true -> "web"
                            else -> "none"
                        },
                        "siteLine" to siteLine,
                        "keepLogin" to keepEnabled,
                    )
                    "getSiteLine" -> siteLine
                    "setSiteLine" -> {
                        val line = if (call.argument<String>("line")?.lowercase() == "cc") "cc" else "net"
                        siteLine = line
                        webStore.writeMeta("line", line)
                        line
                    }
                    "getKeepLogin" -> keepEnabled
                    "setKeepLogin" -> {
                        val enabled = call.argument<Boolean>("enabled") == true
                        keepEnabled = enabled
                        keepStore.writeMeta("enabled", if (enabled) "1" else "0")
                        if (!enabled) keepStore.writeSecret(null)
                        enabled
                    }
                    "testConnection" -> runConnectionTest()
                    "accountAvatar" -> {
                        check(queuedRevision == sessionRevision && sessionCookie?.hasSession == true)
                        val reply = request("action=avatar", sessionCookie)
                        check(queuedRevision == sessionRevision)
                        require(reply.bytes.size <= 2 * 1024 * 1024)
                        validateImage(reply.bytes)
                        reply.bytes
                    }
                    "clearSession" -> {
                        store.write(null)
                        webStore.write(null)
                        keepStore.writeSecret(null)
                        sessionCookie = null
                        webCookie = null
                        bookcaseDelIds.clear()
                        clearWebViewCookies()
                        sessionRevision++
                        null
                    }
                    "webLogin" -> {
                        check(queuedRevision == sessionRevision)
                        val username = call.argument<String>("username") ?: ""
                        val password = call.argument<String>("password") ?: ""
                        val cookie = webClient().login(username, password, sessionCookie ?: ApiSessionCookies.empty())
                        webStore.write(cookie.stored())
                        webCookie = cookie
                        null
                    }
                    "publicationPage" -> {
                        check(queuedRevision == sessionRevision)
                        readPublicationPage(
                            call.argument<Int>("library") ?: 0,
                            call.argument<Int>("page") ?: 0,
                        )
                    }
                    "encodeReview" -> {
                        val text = call.argument<String>("text") ?: throw IllegalArgumentException("Missing text")
                        require(text.length <= 10000)
                        if (!charset("GBK").newEncoder().canEncode(text)) {
                            postToMain(Runnable { result.error("REVIEW_ENCODING", "Characters outside the review encoding", null) })
                            return@execute
                        }
                        Base64.encodeToString(URLEncoder.encode(text, "GBK").toByteArray(Charsets.UTF_8), Base64.NO_WRAP)
                    }
                    "illustration" -> illustration(call.argument<String>("url") ?: "")
                    "clearIllustrations" -> synchronized(imageLock) {
                        check(!images.exists() || images.deleteRecursively())
                        null
                    }
                    else -> {
                        val action = if (call.method == "cover") {
                            val id = call.argument<Int>("aid") ?: 0
                            require(id > 0)
                            "action=book&do=cover&aid=$id"
                        } else call.argument<String>("action") ?: ""
                        require(action.isNotBlank() && action.length <= 60000)
                        when (call.method) {
                            "login" -> performLogin(action)
                            "accountRequest" -> {
                                check(queuedRevision == sessionRevision) { "Session changed" }
                                performAccountRequest(action)
                            }
                            else -> {
                                val reply = request(action, null)
                                if (call.method == "request") reply.bytes.toString(Charsets.UTF_8) else reply.bytes
                            }
                        }
                    }
                }
                postToMain(Runnable { result.success(response) })
            } catch (failure: WebCatalogFailure) {
                postToMain(Runnable { result.error(failure.code, failure.publicMessage, null) })
            } catch (_: SocketTimeoutException) {
                postToMain(Runnable { result.error("NETWORK_TIMEOUT", "连接超时，请检查网络或切换线路后重试", null) })
            } catch (_: UnknownHostException) {
                postToMain(Runnable { result.error("NETWORK_TIMEOUT", "无法解析文库域名，请检查网络或切换 NET/CC 线路", null) })
            } catch (_: ConnectException) {
                postToMain(Runnable { result.error("NETWORK_TIMEOUT", "无法连接到文库服务器，请稍后重试", null) })
            } catch (http: RelayHttpException) {
                val code = if (http.status == 403 || http.status == 503) "CLOUDFLARE_CHALLENGE" else "HTTP_STATUS"
                val message = if (code == "CLOUDFLARE_CHALLENGE") {
                    "当前节点受安全验证拦截 (${http.status})，请使用「在官网页面登录」"
                } else {
                    "服务端返回状态异常 (${http.status})，请稍后重试"
                }
                postToMain(Runnable { result.error(code, message, null) })
            } catch (_: IOException) {
                postToMain(Runnable { result.error("NETWORK_ERROR", "网络通信失败，请检查网络连接", null) })
            } catch (_: Exception) {
                // Never expose actions, credentials or cookie-bearing exceptions.
                postToMain(Runnable { result.error("LEGACY_API_ERROR", "请求或本地会话读取失败", null) })
            } catch (_: LinkageError) {
                postToMain(Runnable { result.error("LEGACY_API_RUNTIME", "Legacy runtime unavailable", null) })
            }
        }
    }

    private fun runConnectionTest(): Map<String, Any> {
        val primary = webClient(siteLine).testConnection(webCookie)
        if (primary.ok) {
            return mapOf(
                "ok" to true,
                "message" to primary.message,
                "line" to siteLine,
                "challengeRequired" to false,
            )
        }
        val alt = WenkuWebCatalogClient.alternateLine(siteLine)
        if (!primary.challengeRequired) {
            val secondary = try {
                webClient(alt).testConnection(webCookie)
            } catch (_: Exception) {
                null
            }
            if (secondary?.ok == true) {
                return mapOf(
                    "ok" to false,
                    "message" to "当前 ${siteLine.uppercase()} 线路不可用，建议切换至 ${alt.uppercase()} (${secondary.message})",
                    "line" to siteLine,
                    "challengeRequired" to false,
                )
            }
        }
        return mapOf(
            "ok" to false,
            "message" to primary.message,
            "line" to siteLine,
            "challengeRequired" to primary.challengeRequired,
        )
    }

    private fun performLogin(action: String): String {
        require(action.startsWith("action=login&") || action.startsWith("action=loginemail&"))
        val params = parseFormParams(action)
        val username = params["username"] ?: ""
        val password = params["password"] ?: ""
        val mode = if (action.startsWith("action=loginemail&")) "email" else "user"

        var relayFailure: Exception? = null
        try {
            val reply = request(action, null)
            val text = reply.bytes.toString(Charsets.UTF_8).trim()
            if (text == "1") {
                val cookie = ApiSessionCookies.empty().merge(reply.cookies)
                check(cookie.hasSession) { "Missing session" }
                store.write(cookie.stored())
                webStore.write(null)
                webCookie = null
                bookcaseDelIds.clear()
                sessionCookie = cookie
                sessionRevision++
                persistKeepCredentialsIfEnabled(mode, username, password)
                return "1"
            }
            // Explicit credential rejection from relay (2/3/4/etc.)
            if (text.isNotEmpty() && text != "0") {
                return text
            }
        } catch (failure: Exception) {
            relayFailure = failure
        }

        // Relay failed or returned empty: fall back to official website session login.
        if (username.isNotBlank() && password.isNotBlank() && mode != "email") {
            val cookie = try {
                loginWebsiteWithFallback(username, password)
            } catch (webError: WebCatalogFailure) {
                if (webError.code == "WEB_LOGIN_FAILED") {
                    if (webError.publicMessage.contains("不存在")) return "2"
                    if (webError.publicMessage.contains("密码")) return "3"
                }
                throw webError
            }
            webStore.write(cookie.stored())
            webCookie = cookie
            store.write(null)
            sessionCookie = null
            bookcaseDelIds.clear()
            sessionRevision++
            persistKeepCredentialsIfEnabled(mode, username, password)
            return "1"
        }

        if (relayFailure != null) {
            if (mode == "email") {
                throw WebCatalogFailure("WEB_LOGIN_FAILED", "邮箱直连接口暂不可用，请改用用户名登录或点击「在官网页面登录」")
            }
            throw relayFailure
        }
        throw WebCatalogFailure("WEB_LOGIN_FAILED", "登录失败，请使用「在官网页面登录」或检查账号密码")
    }

    private fun loginWebsiteWithFallback(username: String, password: String): ApiSessionCookies {
        return try {
            webClient(siteLine).login(username, password, ApiSessionCookies.empty())
        } catch (firstError: Exception) {
            if (firstError is WebCatalogFailure && (firstError.code == "WEB_LOGIN_FAILED" || firstError.code == "WEB_CHALLENGE")) {
                throw firstError
            }
            val alt = WenkuWebCatalogClient.alternateLine(siteLine)
            val cookie = webClient(alt).login(username, password, ApiSessionCookies.empty())
            siteLine = alt
            webStore.writeMeta("line", alt)
            cookie
        }
    }

    private fun performAccountRequest(action: String): String {
        if (!hasActiveSession() && keepEnabled) {
            tryReconnectWithKeepCredentials()
        }
        val relayCookie = sessionCookie
        if (relayCookie != null) {
            try {
                val reply = request(action, relayCookie)
                val text = reply.bytes.toString(Charsets.UTF_8)
                val next = relayCookie.merge(reply.cookies)
                if (next != relayCookie && text.trim() != "4") {
                    store.write(if (next.hasSession) next.stored() else null)
                    sessionCookie = next.takeIf { it.hasSession }
                }
                if (text.trim() != "4" || webCookie?.hasWebLogin != true) {
                    return text
                }
            } catch (error: Exception) {
                if (webCookie?.hasWebLogin != true) {
                    throw error
                }
            }
        }

        val currentWeb = webCookie ?: return "4"
        return try {
            executeWebsiteAccountAction(action, currentWeb)
        } catch (expired: WebCatalogFailure) {
            if (expired.code == "WEB_SESSION_EXPIRED") {
                if (keepEnabled && tryReconnectWithKeepCredentials()) {
                    val refreshedWeb = webCookie
                    val refreshedRelay = sessionCookie
                    when {
                        refreshedWeb != null -> executeWebsiteAccountAction(action, refreshedWeb)
                        refreshedRelay != null -> request(action, refreshedRelay).bytes.toString(Charsets.UTF_8)
                        else -> "4"
                    }
                } else {
                    "4"
                }
            } else {
                throw expired
            }
        }
    }

    private fun executeWebsiteAccountAction(action: String, cookies: ApiSessionCookies): String {
        return runWithSiteFallback { client ->
            when {
                action == "action=userinfo" -> client.fetchUserInfoXml(cookies)
                action == "action=bookcase" || action.startsWith("action=bookcase&t=") -> {
                    val snapshot = client.fetchBookcaseXml(cookies)
                    bookcaseDelIds.clear()
                    bookcaseDelIds.putAll(snapshot.delIdsByAid)
                    snapshot.xml
                }
                action.startsWith("action=bookcase&do=add&aid=") -> {
                    val aid = action.substringAfter("aid=").substringBefore('&').toIntOrNull()
                        ?: throw IllegalArgumentException("Invalid aid")
                    if (client.addBookcase(aid, cookies)) "1" else "0"
                }
                action.startsWith("action=bookcase&do=del&aid=") -> {
                    val aid = action.substringAfter("aid=").substringBefore('&').toIntOrNull()
                        ?: throw IllegalArgumentException("Invalid aid")
                    var delId = bookcaseDelIds[aid]
                    if (delId == null) {
                        val snapshot = client.fetchBookcaseXml(cookies)
                        bookcaseDelIds.clear()
                        bookcaseDelIds.putAll(snapshot.delIdsByAid)
                        delId = snapshot.delIdsByAid[aid]
                    }
                    if (delId == null) return@runWithSiteFallback "1"
                    val removed = client.removeBookcase(delId, cookies)
                    if (removed) bookcaseDelIds.remove(aid)
                    if (removed) "1" else "0"
                }
                action.startsWith("action=book&do=vote&aid=") || action.startsWith("action=bookcase&do=vote&aid=") -> {
                    val aid = action.substringAfter("aid=").substringBefore('&').toIntOrNull()
                        ?: throw IllegalArgumentException("Invalid aid")
                    if (client.recommendBook(aid, cookies)) "1" else "0"
                }
                action == "action=logout" -> if (client.logout(cookies)) "1" else "0"
                action == "action=block&do=sign" ->
                    throw WebCatalogFailure("WEB_UNAVAILABLE", "当前使用官网会话，每日签到暂不可用；账号仍保持登录")
                else ->
                    throw WebCatalogFailure("WEB_UNAVAILABLE", "该操作暂不支持官网会话模式；账号仍保持登录")
            }
        }
    }

    private fun readPublicationPage(library: Int, page: Int): String {
        val relay = sessionCookie
        val currentWeb = webCookie
        if (relay == null && currentWeb?.hasWebLogin == true) {
            return runWithSiteFallback { client -> client.page(library, page, currentWeb).html }
        }
        val session = WenkuPublicationSession(webClient())
        val reply = session.read(library, page, relay, currentWeb) { action, cookie ->
            val response = request(action, cookie)
            WenkuPublicationSession.ApiReply(response.bytes.toString(Charsets.UTF_8), cookie.merge(response.cookies))
        }
        reply.apiCookies?.let { next ->
            if (next != sessionCookie) {
                store.write(if (next.hasSession) next.stored() else null)
                sessionCookie = next.takeIf { it.hasSession }
            }
        }
        reply.webCookies?.let { next ->
            if (next != webCookie) {
                webStore.write(if (next.hasWebLogin) next.stored() else null)
                webCookie = next.takeIf { it.hasWebLogin }
            }
        }
        return reply.body
    }

    private fun <T> runWithSiteFallback(block: (WenkuWebCatalogClient) -> T): T {
        return try {
            block(webClient(siteLine))
        } catch (error: IOException) {
            val alt = WenkuWebCatalogClient.alternateLine(siteLine)
            block(webClient(alt))
        }
    }

    private fun persistKeepCredentialsIfEnabled(mode: String, username: String, password: String) {
        if (!keepEnabled || username.isBlank() || password.isBlank()) return
        keepStore.writeSecret("$mode\n$username\n$password")
    }

    private fun tryReconnectWithKeepCredentials(): Boolean {
        val secret = keepStore.readSecret() ?: return false
        val parts = secret.split('\n', limit = 3)
        if (parts.size != 3) return false
        val (mode, username, password) = parts
        if (username.isBlank() || password.isBlank()) return false
        val action = "${if (mode == "email") "action=loginemail" else "action=login"}&username=${URLEncoder.encode(username, "UTF-8")}&password=${URLEncoder.encode(password, "UTF-8")}"
        return try {
            performLogin(action).trim() == "1"
        } catch (_: Exception) {
            false
        }
    }

    private fun parseFormParams(action: String): Map<String, String> {
        val map = LinkedHashMap<String, String>()
        for (pair in action.split('&')) {
            val idx = pair.indexOf('=')
            if (idx <= 0) continue
            val k = pair.substring(0, idx)
            val v = try {
                URLDecoder.decode(pair.substring(idx + 1), "UTF-8")
            } catch (_: Exception) {
                pair.substring(idx + 1)
            }
            map[k] = v
        }
        return map
    }

    private fun clearWebViewCookies() {
        val latch = CountDownLatch(1)
        postToMain(Runnable {
            try {
                val manager = CookieManager.getInstance()
                manager.removeAllCookies {
                    try {
                        manager.flush()
                    } catch (_: Exception) {
                    }
                    latch.countDown()
                }
            } catch (_: Exception) {
                latch.countDown()
            }
        })
        try {
            latch.await(1, TimeUnit.SECONDS)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
    }

    private fun request(action: String, cookie: ApiSessionCookies?): Response {
        val version = TokenManager.getMagicVersionCpp("1.30")
        val encoded = Base64.encodeToString(action.toByteArray(Charsets.UTF_8), Base64.NO_WRAP)
        val body = "appver=${URLEncoder.encode(version, "UTF-8")}&request=${URLEncoder.encode(encoded, "UTF-8")}&timetoken=${System.currentTimeMillis()}"
        val connection = (URL("https://wenku8-relay.mewx.org/").openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            setRequestProperty("Accept-Encoding", "gzip")
            setRequestProperty("Content-Type", "application/x-www-form-urlencoded; charset=UTF-8")
            cookie?.let { setRequestProperty("Cookie", it.header()) }
            connectTimeout = 6000
            readTimeout = 12000
            doOutput = true
            instanceFollowRedirects = false
        }
        try {
            connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            val status = connection.responseCode
            if (status !in 200..299) throw RelayHttpException(status)
            val cookies = connection.headerFields.entries
                .filter { it.key?.equals("Set-Cookie", ignoreCase = true) == true }
                .flatMap { it.value }
            val stream = if (connection.contentEncoding?.contains("gzip", ignoreCase = true) == true) {
                GZIPInputStream(BufferedInputStream(connection.inputStream))
            } else connection.inputStream
            return Response(stream.use { readBounded(it, 8 * 1024 * 1024) }, cookies)
        } catch (failure: Exception) {
            // The existing catalogue relay already uses Cloudflare. Only
            // public image bytes use the small spare gateway allowance.
            if (cookie == null) publicGateway.cover(action)?.let { bytes ->
                validateImage(bytes)
                return Response(bytes, emptyList())
            }
            throw failure
        } finally {
            connection.disconnect()
        }
    }

    private fun illustration(raw: String): ByteArray = synchronized(imageLock) {
        val url = IllustrationUrlPolicy.parse(raw)
        val name = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray()).joinToString("") { "%02x".format(it) }
        val file = File(images, name)
        if (file.isFile) {
            try {
                require(file.length() in 1..(8 * 1024 * 1024))
                val cached = file.readBytes()
                validateImage(cached)
                file.setLastModified(System.currentTimeMillis())
                return@synchronized cached
            } catch (_: Exception) { file.delete() }
        }
        val bytes = downloadIllustration(url)
        try {
            images.mkdirs()
            val temporary = File(images, "$name.part")
            temporary.writeBytes(bytes)
            check(temporary.renameTo(file))
            val cached = images.listFiles()?.filter { it.isFile } ?: emptyList()
            var size = cached.sumOf { it.length() }
            for (old in cached.sortedBy { it.lastModified() }) {
                if (size <= 256L * 1024 * 1024) break
                if (old != file) { val length = old.length(); if (old.delete()) size -= length }
            }
        } catch (_: Exception) { /* An online illustration survives a cache write error. */ }
        bytes
    }

    private fun downloadIllustration(source: URL): ByteArray {
        try {
            return downloadOriginalIllustration(source)
        } catch (failure: Exception) {
            publicGateway.image(source)?.let { bytes ->
                try { validateImage(bytes); return bytes } catch (_: Exception) { /* Preserve original failure. */ }
            }
            throw failure
        }
    }

    private fun downloadOriginalIllustration(source: URL): ByteArray {
        var url = source
        for (hop in 0..3) {
            val connection = (url.openConnection() as HttpURLConnection).apply {
                connectTimeout = 5000
                readTimeout = 12000
                instanceFollowRedirects = false
            }
            try {
                val status = connection.responseCode
                if (status in setOf(301, 302, 303, 307, 308)) {
                    check(hop < 3) { "Too many image redirects" }
                    val location = connection.getHeaderField("Location")
                    require(!location.isNullOrBlank())
                    url = IllustrationUrlPolicy.redirect(url, location)
                } else {
                    check(status in 200..299)
                    val bytes = connection.inputStream.use { readBounded(it, 8 * 1024 * 1024) }
                    validateImage(bytes)
                    return bytes
                }
            } finally {
                connection.disconnect()
            }
        }
        error("Image redirect limit")
    }

    private fun validateImage(bytes: ByteArray) {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        require(bounds.outWidth > 0 && bounds.outHeight > 0 &&
            bounds.outWidth.toLong() * bounds.outHeight <= 50_000_000L)
    }

    private fun readBounded(input: java.io.InputStream, limit: Int): ByteArray {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            require(output.size() + count <= limit)
            output.write(buffer, 0, count)
        }
        return output.toByteArray()
    }

    fun close() {
        io.shutdown()
        accounts.shutdown()
        imageIo.shutdown()
    }
}

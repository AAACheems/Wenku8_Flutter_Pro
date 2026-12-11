package org.mewx.wenku8_flutter

import org.jsoup.Jsoup
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder
import java.util.zip.GZIPInputStream

internal class WebCatalogFailure(val code: String, val publicMessage: String) : Exception(publicMessage)

/** Official website session, deliberately separate from the API relay session. */
internal class WenkuWebCatalogClient(
    private val origin: URL = URL("https://www.wenku8.net/"),
    private val connect: (URL) -> HttpURLConnection = { it.openConnection() as HttpURLConnection },
    private val userAgent: String = DEFAULT_USER_AGENT,
    private val browserFetch: ((URL, String) -> Page?)? = null,
) {
    data class Page(val html: String, val cookies: ApiSessionCookies)
    data class BookcaseSnapshot(val xml: String, val delIdsByAid: Map<Int, Int>)
    data class ConnectionProbe(val ok: Boolean, val message: String, val challengeRequired: Boolean = false)

    fun login(username: String, password: String, account: ApiSessionCookies = ApiSessionCookies.empty()): ApiSessionCookies {
        require(username.isNotBlank() && username.length <= 254 && password.length in 1..30)
        val encoder = charset("GBK").newEncoder()
        if (!encoder.canEncode(username) || !encoder.canEncode(password)) {
            throw WebCatalogFailure("WEB_LOGIN_FAILED", "官网账号使用 GBK 编码，无法提交这些字符")
        }
        val body = "username=${URLEncoder.encode(username, "GBK")}&password=${URLEncoder.encode(password, "GBK")}&action=login&usecookie=315360000"
        // Seed the site's PHP session before submitting the same transient
        // account login. No second password form or stored password is needed.
        val initial = request(URL(origin, "login.php"), account.websiteSession())
        val reply = request(URL(origin, "login.php?do=submit"), initial.cookies, body)
        if (!reply.cookies.hasWebLogin) {
            if (isCloudflareChallenge(reply.html)) {
                throw WebCatalogFailure("WEB_CHALLENGE", "官网需要安全验证，请点击「在官网页面登录」")
            }
            val message = when {
                reply.html.contains("验证码") || reply.html.contains("校验码") ->
                    "官网要求验证码验证，请点击「在官网页面登录」"
                reply.html.contains("密码错误") || reply.html.contains("密码不正确") ->
                    "账号或密码错误"
                reply.html.contains("不存在") || reply.html.contains("没有该用户") || reply.html.contains("用户名错误") ->
                    "该文库账号不存在"
                else -> "官网未接受本次账号登录，请检查密码或使用「在官网页面登录」"
            }
            throw WebCatalogFailure("WEB_LOGIN_FAILED", message)
        }
        return reply.cookies
    }

    fun page(library: Int, page: Int, cookies: ApiSessionCookies?): Page {
        require(library in 1..10000 && page in 1..100000)
        if (cookies == null) throw WebCatalogFailure("WEB_LOGIN_REQUIRED", "请先登录文库账号")
        return request(URL(origin, "modules/article/articlelist.php?class=$library&sort=lastupdate&page=$page"), cookies)
    }

    fun testConnection(cookies: ApiSessionCookies? = null): ConnectionProbe {
        val started = System.nanoTime()
        val path = if (cookies?.hasWebLogin == true) "userdetail.php" else "login.php"
        return try {
            val probe = request(URL(origin, path), cookies ?: ApiSessionCookies.empty())
            val elapsedMs = ((System.nanoTime() - started) / 1_000_000L).coerceAtLeast(1L)
            if (isCloudflareChallenge(probe.html)) {
                ConnectionProbe(false, "官网触发安全验证，请点击「在官网页面登录」完成验证", challengeRequired = true)
            } else {
                ConnectionProbe(true, "连接正常 (${origin.host}, ${elapsedMs}ms)")
            }
        } catch (error: WebCatalogFailure) {
            ConnectionProbe(false, error.publicMessage, challengeRequired = error.code == "WEB_CHALLENGE")
        }
    }

    fun profileXmlFromCookie(cookies: ApiSessionCookies?): String? {
        val raw = cookies?.cookie("jieqiUserInfo") ?: return null
        val fields = parseJieqiUserInfo(raw)
        val uid = fields["jieqiUserId"]?.let { extractDigits(it) } ?: return null
        val uname = fields["jieqiUserName"]?.takeIf { it.isNotBlank() } ?: return null
        val rank = fields["jieqiUserHonor_un"]?.takeIf { it.isNotBlank() }
            ?: fields["jieqiUserGroupName_un"]?.takeIf { it.isNotBlank() }
            ?: "会员"
        return buildProfileXml(
            uid = uid,
            uname = uname,
            nickname = uname,
            rank = rank,
            score = "0",
            exp = "0",
        )
    }

    fun fetchUserInfoXml(cookies: ApiSessionCookies?): String {
        if (cookies == null || (!cookies.hasWebLogin && !cookies.hasSession)) {
            throw WebCatalogFailure("WEB_LOGIN_REQUIRED", "请先登录文库账号")
        }
        val reply = try {
            request(URL(origin, "userdetail.php"), cookies)
        } catch (failure: WebCatalogFailure) {
            if (failure.code == "WEB_CHALLENGE" || failure.code == "WEB_LOGIN_REQUIRED" || failure.code == "WEB_SESSION_EXPIRED") {
                throw failure
            }
            profileXmlFromCookie(cookies)?.let { return it }
            throw failure
        }
        ensureLoggedInPage(reply.html)
        val doc = Jsoup.parse(reply.html)
        val fields = linkedMapOf<String, String>()
        for (row in doc.select("table tr")) {
            val cells = row.select("th, td")
            if (cells.size >= 2) {
                val label = cells[0].text().trim().removeSuffix(":").removeSuffix("：")
                val value = cells[1].text().trim()
                if (label.isNotEmpty()) fields[label] = value
            }
        }
        val cookieFields = cookies.cookie("jieqiUserInfo")?.let(::parseJieqiUserInfo).orEmpty()
        val uid = (firstField(fields, listOf("用户ID", "用户id", "UID", "uid"))?.let(::extractDigits))
            ?: cookieFields["jieqiUserId"]?.let(::extractDigits)
            ?: ""
        val uname = (firstField(fields, listOf("用户名", "账号")))?.takeIf { it.isNotBlank() }
            ?: cookieFields["jieqiUserName"]?.takeIf { it.isNotBlank() }
            ?: ""
        if (uid.isEmpty() || uname.isEmpty()) {
            throw WebCatalogFailure("WEB_SESSION_EXPIRED", "官网会话已失效，请重新登录")
        }
        val nickname = firstField(fields, listOf("昵称"))?.takeIf { it.isNotBlank() } ?: uname
        val rank = firstField(fields, listOf("头衔", "等级", "用户等级"))?.takeIf { it.isNotBlank() }
            ?: cookieFields["jieqiUserHonor_un"]?.takeIf { it.isNotBlank() }
            ?: cookieFields["jieqiUserGroupName_un"]?.takeIf { it.isNotBlank() }
            ?: "会员"
        val score = firstField(fields, listOf("现有积分", "积分"))?.let(::extractDigits) ?: "0"
        val exp = firstField(fields, listOf("经验值", "经验"))?.let(::extractDigits) ?: "0"
        return buildProfileXml(uid, uname, nickname, rank, score, exp)
    }

    fun fetchBookcaseXml(cookies: ApiSessionCookies?): BookcaseSnapshot {
        if (cookies == null || (!cookies.hasWebLogin && !cookies.hasSession)) {
            throw WebCatalogFailure("WEB_LOGIN_REQUIRED", "请先登录文库账号")
        }
        val reply = request(URL(origin, "modules/article/bookcase.php"), cookies)
        ensureLoggedInPage(reply.html)
        val doc = Jsoup.parse(reply.html)

        data class BookEntry(
            val aid: Int,
            var title: String = "",
            var chapterCid: Int = 0,
            var chapterTitle: String = "",
            var date: String = "",
            var delId: Int = 0,
        )

        val entries = linkedMapOf<Int, BookEntry>()
        val delIds = linkedMapOf<Int, Int>()

        // 1. Live www.wenku8.net bookcase layout: a[href*=readbookcase] + input[name^=checkid]
        for (anchor in doc.select("a[href*=readbookcase]")) {
            val href = anchor.attr("href")
            val aid = Regex("[?&]aid=(\\d+)").find(href)?.groupValues?.get(1)?.toIntOrNull() ?: continue
            val row = anchor.closest("tr")
            val checkboxId = row?.selectFirst("input[type=checkbox][name^=checkid]")
                ?.attr("value")?.toIntOrNull()
            val bidFromHref = Regex("[?&]bid=(\\d+)").find(href)?.groupValues?.get(1)?.toIntOrNull()
            val rowDelId = checkboxId ?: bidFromHref ?: aid

            val entry = entries.getOrPut(aid) { BookEntry(aid = aid, delId = rowDelId) }
            if (checkboxId != null || entry.delId == 0) {
                entry.delId = rowDelId
            }

            val cid = Regex("[?&]cid=(\\d+)").find(href)?.groupValues?.get(1)?.toIntOrNull()
            val linkText = anchor.text().trim()
            if (cid != null) {
                entry.chapterCid = cid
                if (linkText.isNotEmpty()) entry.chapterTitle = linkText
            } else if (entry.title.isEmpty() && linkText.isNotEmpty()) {
                entry.title = linkText
            }

            if (entry.date.isEmpty() && row != null) {
                entry.date = extractRowDate(row)
            }
        }

        // 2. Fallback layout: articleinfo.php / /book/{aid}.htm + delid={id}
        if (entries.isEmpty()) {
            for (row in doc.select("table tr")) {
                val aidLink = row.selectFirst("a[href*=articleinfo.php], a[href*=/book/]") ?: continue
                val aid = parseArticleId(aidLink.attr("href")) ?: continue
                if (entries.containsKey(aid)) continue
                val title = aidLink.text().trim()
                val delLink = row.selectFirst("a[href*=delid=], input[name^=checkid]")
                val delId = when {
                    delLink == null -> aid
                    delLink.tagName() == "a" ->
                        Regex("delid=(\\d+)").find(delLink.attr("href"))?.groupValues?.get(1)?.toIntOrNull() ?: aid
                    else -> delLink.attr("value").toIntOrNull() ?: aid
                }
                val chapterLink = row.selectFirst("a[href*=cid=], a[href*=.htm]:not([href*=/book/])")
                val cid = chapterLink?.let {
                    Regex("cid=(\\d+)|/(\\d+)\\.htm").find(it.attr("href"))
                        ?.let { m -> (m.groupValues[1].ifEmpty { m.groupValues[2] }).toIntOrNull() }
                } ?: 0
                entries[aid] = BookEntry(
                    aid = aid,
                    title = title,
                    chapterCid = cid,
                    chapterTitle = chapterLink?.text()?.trim().orEmpty(),
                    date = extractRowDate(row),
                    delId = delId,
                )
            }
        }

        val xml = buildString {
            append("<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<metadata>\n")
            for (entry in entries.values) {
                val title = entry.title.ifEmpty { "书目 ${entry.aid}" }
                delIds[entry.aid] = entry.delId.takeIf { it > 0 } ?: entry.aid
                append("<book aid=\"${entry.aid}\" date=\"${escapeXml(entry.date)}\">\n")
                append("<name>${escapeXml(title)}</name>\n")
                append("<chapter cid=\"${entry.chapterCid}\">${escapeXml(entry.chapterTitle)}</chapter>\n")
                append("</book>\n")
            }
            append("</metadata>")
        }
        return BookcaseSnapshot(xml, delIds)
    }

    fun addBookcase(aid: Int, cookies: ApiSessionCookies?): Boolean {
        if (cookies == null || (!cookies.hasWebLogin && !cookies.hasSession)) {
            throw WebCatalogFailure("WEB_LOGIN_REQUIRED", "请先登录文库账号")
        }
        val reply = request(URL(origin, "modules/article/addbookcase.php?bid=$aid"), cookies)
        ensureLoggedInPage(reply.html)
        return true
    }

    fun removeBookcase(delId: Int, cookies: ApiSessionCookies?): Boolean {
        if (cookies == null || (!cookies.hasWebLogin && !cookies.hasSession)) {
            throw WebCatalogFailure("WEB_LOGIN_REQUIRED", "请先登录文库账号")
        }
        val reply = request(URL(origin, "modules/article/bookcase.php?delid=$delId"), cookies)
        ensureLoggedInPage(reply.html)
        return true
    }

    fun recommendBook(aid: Int, cookies: ApiSessionCookies?): Boolean {
        if (cookies == null || (!cookies.hasWebLogin && !cookies.hasSession)) {
            throw WebCatalogFailure("WEB_LOGIN_REQUIRED", "请先登录文库账号")
        }
        val reply = request(URL(origin, "modules/article/uservote.php?id=$aid"), cookies)
        ensureLoggedInPage(reply.html)
        return !reply.html.contains("失败") && !reply.html.contains("达到上限")
    }

    fun logout(cookies: ApiSessionCookies?): Boolean {
        if (cookies == null) return true
        return try {
            request(URL(origin, "logout.php"), cookies)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun ensureLoggedInPage(html: String) {
        if (isCloudflareChallenge(html)) {
            throw WebCatalogFailure("WEB_CHALLENGE", "官网触发安全验证，请点击「在官网页面登录」完成验证")
        }
        if (html.contains("请先登录") || (html.contains("用户登录") && html.contains("do=submit"))) {
            throw WebCatalogFailure("WEB_SESSION_EXPIRED", "官网会话已失效，请重新登录")
        }
    }

    private fun request(start: URL, initial: ApiSessionCookies, form: String? = null): Page {
        var url = start
        var cookies = initial
        var body = form
        for (hop in 0..3) {
            val connection = connect(url).apply {
                connectTimeout = 8000
                readTimeout = 15000
                instanceFollowRedirects = false
                setRequestProperty("User-Agent", userAgent)
                setRequestProperty("Accept-Encoding", "gzip")
                setRequestProperty("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
                setRequestProperty("Accept-Language", "zh-CN,zh;q=0.9,en;q=0.8")
                setRequestProperty("Upgrade-Insecure-Requests", "1")
                if (cookies.header().isNotEmpty()) setRequestProperty("Cookie", cookies.header())
                if (body != null) {
                    requestMethod = "POST"
                    doOutput = true
                    setRequestProperty("Content-Type", "application/x-www-form-urlencoded; charset=GBK")
                    setRequestProperty("Referer", URL(origin, "login.php").toString())
                }
            }
            try {
                body?.let { data -> connection.outputStream.use { it.write(data.toByteArray(Charsets.US_ASCII)) } }
                val status = connection.responseCode
                val headers = connection.headerFields.entries
                    .filter { it.key?.equals("Set-Cookie", true) == true }
                    .flatMap { it.value }
                cookies = cookies.merge(headers)
                if (status in setOf(301, 302, 303, 307, 308)) {
                    val location = connection.getHeaderField("Location")
                        ?: throw WebCatalogFailure("WEB_RESPONSE", "分类跳转地址无效")
                    val next = URL(url, location)
                    val allowedHost = next.host == origin.host ||
                        (origin.host in OFFICIAL_HOSTS && next.host in OFFICIAL_HOSTS)
                    if (hop == 3 || next.protocol != origin.protocol || !allowedHost || next.port != origin.port || next.userInfo != null) {
                        throw WebCatalogFailure("WEB_RESPONSE", "分类连接地址发生变化，请稍后重试")
                    }
                    url = next
                    if (status !in setOf(307, 308)) body = null
                    continue
                }
                if (status == 403 || status == 429 || status == 503) {
                    val mitigated = connection.getHeaderField("cf-mitigated")?.equals("challenge", true) == true
                    val errorHtml = readErrorPreview(connection)
                    val isChallenge = mitigated || isCloudflareChallenge(errorHtml)
                    if (body == null && (status == 403 || status == 503 || isChallenge)) {
                        tryBrowserFallback(url)?.let { return it }
                    }
                    if (isChallenge) {
                        throw WebCatalogFailure("WEB_CHALLENGE", "官网触发安全验证，请点击「在官网页面登录」完成验证")
                    }
                    if (status == 403 || status == 429) {
                        throw WebCatalogFailure("WEB_UNAVAILABLE", "官网暂时拒绝分类请求，请稍后重试；当前账号仍保持登录")
                    }
                    throw WebCatalogFailure("WEB_UNAVAILABLE", "官网服务暂时不可用，请稍后重试")
                }
                if (status !in 200..299) {
                    throw WebCatalogFailure("WEB_UNAVAILABLE", "官网分类暂时不可用，请稍后重试")
                }
                val stream = if (connection.contentEncoding?.contains("gzip", true) == true) {
                    GZIPInputStream(connection.inputStream)
                } else {
                    connection.inputStream
                }
                val bytes = readBounded(stream)
                val utf8 = connection.contentType?.contains("utf-8", true) == true ||
                    bytes.take(2048).toByteArray().toString(Charsets.ISO_8859_1)
                        .contains(Regex("charset\\s*=\\s*[\"']?utf-8", RegexOption.IGNORE_CASE))
                val html = bytes.toString(if (utf8) Charsets.UTF_8 else charset("GB18030"))
                if (body == null && isCloudflareChallenge(html)) {
                    tryBrowserFallback(url)?.let { return it }
                    throw WebCatalogFailure("WEB_CHALLENGE", "官网触发安全验证，请点击「在官网页面登录」完成验证")
                }
                return Page(html, cookies)
            } finally {
                connection.disconnect()
            }
        }
        throw WebCatalogFailure("WEB_RESPONSE", "分类跳转次数过多")
    }

    private fun tryBrowserFallback(url: URL): Page? {
        val fetcher = browserFetch ?: return null
        val page = fetcher.invoke(url, userAgent) ?: return null
        if (isCloudflareChallenge(page.html)) {
            throw WebCatalogFailure("WEB_CHALLENGE", "官网触发安全验证，请点击「在官网页面登录」完成验证")
        }
        return page
    }

    private fun readErrorPreview(connection: HttpURLConnection): String = try {
        val raw = connection.errorStream ?: return ""
        val stream = if (connection.contentEncoding?.contains("gzip", true) == true) GZIPInputStream(raw) else raw
        readBounded(stream).toString(Charsets.UTF_8)
    } catch (_: Exception) {
        ""
    }

    private fun readBounded(stream: InputStream): ByteArray = stream.use { input ->
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            if (output.size() + read > 2 * 1024 * 1024) {
                throw WebCatalogFailure("WEB_RESPONSE", "分类页面超过大小限制")
            }
            output.write(buffer, 0, read)
        }
        output.toByteArray()
    }

    companion object {
        const val DEFAULT_USER_AGENT =
            "Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"

        val OFFICIAL_HOSTS = setOf("www.wenku8.net", "wenku8.net", "www.wenku8.cc", "wenku8.cc")

        fun originFor(line: String): URL = when (line.lowercase()) {
            "cc" -> URL("https://www.wenku8.cc/")
            else -> URL("https://www.wenku8.net/")
        }

        fun alternateLine(line: String): String = if (line.lowercase() == "cc") "net" else "cc"

        internal fun isCloudflareChallenge(html: String): Boolean {
            if (html.isEmpty()) return false
            val head = html.take(24_000)
            val title = Regex("<title[^>]*>(.*?)</title>", RegexOption.DOT_MATCHES_ALL)
                .find(head)?.groupValues?.get(1)?.lowercase().orEmpty()
            if (title.contains("just a moment") ||
                title.contains("attention required") ||
                title.contains("checking your browser")
            ) {
                return true
            }
            return head.contains("Just a moment", ignoreCase = true) ||
                head.contains("challenge-platform", ignoreCase = true) ||
                head.contains("cf-browser-verification", ignoreCase = true) ||
                head.contains("cf_chl_opt", ignoreCase = true) ||
                head.contains("challenges.cloudflare.com", ignoreCase = true) ||
                head.contains("enable javascript and cookies to continue", ignoreCase = true)
        }

        internal fun parseJieqiUserInfo(raw: String): Map<String, String> {
            val decoded = runCatching { URLDecoder.decode(raw, "UTF-8") }.getOrDefault(raw)
            val result = linkedMapOf<String, String>()
            for (part in decoded.split(',')) {
                val idx = part.indexOf('=')
                if (idx <= 0) continue
                val key = part.substring(0, idx).trim()
                val valueRaw = part.substring(idx + 1).trim()
                val value = if (valueRaw.contains("&#")) Jsoup.parse(valueRaw).text() else valueRaw
                if (key.isNotEmpty()) result[key] = value
            }
            return result
        }

        private fun buildProfileXml(
            uid: String,
            uname: String,
            nickname: String,
            rank: String,
            score: String,
            exp: String,
        ): String = buildString {
            append("<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<metadata>\n")
            append("<item name=\"uid\">${escapeXml(uid)}</item>\n")
            append("<item name=\"uname\">${escapeXml(uname)}</item>\n")
            append("<item name=\"nickname\">${escapeXml(nickname)}</item>\n")
            append("<item name=\"rank\">${escapeXml(rank)}</item>\n")
            append("<item name=\"score\">${escapeXml(score)}</item>\n")
            append("<item name=\"experience\">${escapeXml(exp)}</item>\n")
            append("</metadata>")
        }

        private fun extractRowDate(row: org.jsoup.nodes.Element): String =
            row.select("td").map { it.text().trim() }
                .firstOrNull { Regex("\\d{4}-\\d{2}-\\d{2}|\\d{2}-\\d{2}").containsMatchIn(it) }
                ?.let { Regex("(\\d{4}-\\d{2}-\\d{2}|\\d{2}-\\d{2})").find(it)?.value }
                ?: ""

        private fun parseArticleId(href: String): Int? =
            Regex("(?:articleinfo\\.php\\?id=|/book/)(\\d+)").find(href)?.groupValues?.get(1)?.toIntOrNull()

        private fun firstField(fields: Map<String, String>, keys: List<String>): String? {
            for (key in keys) {
                fields[key]?.let { return it }
            }
            for ((k, v) in fields) {
                if (keys.any { k.contains(it, ignoreCase = true) }) return v
            }
            return null
        }

        private fun extractDigits(text: String): String? = Regex("(\\d+)").find(text)?.groupValues?.get(1)

        private fun escapeXml(value: String): String = buildString(value.length) {
            for (ch in value) {
                when (ch) {
                    '&' -> append("&amp;")
                    '<' -> append("&lt;")
                    '>' -> append("&gt;")
                    '"' -> append("&quot;")
                    '\'' -> append("&apos;")
                    else -> append(ch)
                }
            }
        }
    }
}

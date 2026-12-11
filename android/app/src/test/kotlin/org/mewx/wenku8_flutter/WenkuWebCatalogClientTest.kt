package org.mewx.wenku8_flutter

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL

class WenkuWebCatalogClientTest {
    private class Reply(url: URL, val status: Int = 200, val html: String = "书目", val headers: Map<String, List<String>> = emptyMap()) : HttpURLConnection(url) {
        val output = ByteArrayOutputStream()
        override fun connect() {}
        override fun disconnect() {}
        override fun usingProxy() = false
        override fun getResponseCode() = status
        override fun getHeaderFields() = headers
        override fun getHeaderField(name: String) = headers.entries.firstOrNull { it.key.equals(name, true) }?.value?.firstOrNull()
        override fun getContentType() = "text/html; charset=gbk"
        override fun getInputStream() = ByteArrayInputStream(html.toByteArray(charset("GBK")))
        override fun getErrorStream() = if (status >= 400) ByteArrayInputStream(html.toByteArray(Charsets.UTF_8)) else null
        override fun getOutputStream() = output
    }
    @Test fun officialLoginUsesGbkFormAndRetainsSeparateWebJar() {
        lateinit var reply: Reply
        var requests = 0
        val client = WenkuWebCatalogClient(connect = { url ->
            requests++
            Reply(url, headers = mapOf("Set-Cookie" to if (requests == 1) listOf("PHPSESSID=initial-session-123456; Path=/") else listOf("PHPSESSID=web-session-123456; Path=/", "jieqiUserInfo=web-user; Path=/"))).also { reply = it }
        })
        val web = client.login("用户名", "密码")
        assertTrue(web.hasWebLogin)
        assertEquals("/login.php", reply.url.path)
        assertEquals("do=submit", reply.url.query)
        assertEquals("POST", reply.requestMethod)
        assertTrue(reply.output.toString("US-ASCII").contains("username=%D3%C3%BB%A7%C3%FB&password=%C3%DC%C2%EB"))
        assertEquals(2, requests)
        assertEquals("PHPSESSID=initial-session-123456", reply.getRequestProperty("Cookie"))
        assertEquals(web, ApiSessionCookies.fromStored(web.stored(), requireSession = false))
    }
    @Test fun categoryUsesClassNotLegacyApiSortAndDecodesGbk() {
        lateinit var reply: Reply
        val web = ApiSessionCookies.empty().merge(listOf("jieqiUserInfo=web-user; Path=/"))
        val client = WenkuWebCatalogClient(connect = { url -> Reply(url, html = "电击文库").also { reply = it } })
        assertEquals("电击文库", client.page(3, 2, web).html)
        assertEquals("class=3&sort=lastupdate&page=2", reply.url.query)
        assertEquals("jieqiUserInfo=web-user", reply.getRequestProperty("Cookie"))
        assertEquals(web, ApiSessionCookies.fromStored(web.stored(), requireSession = false))
    }
    @Test fun crossOriginRedirectNeverReceivesCredentials() {
        var requests = 0
        val client = WenkuWebCatalogClient(connect = { url ->
            requests++; Reply(url, status = 307, headers = mapOf("Location" to listOf("https://unrelated.invalid/login")))
        })
        assertThrows(WebCatalogFailure::class.java) { client.login("reader", "secret") }
        assertEquals(1, requests)
    }
    @Test fun forbiddenIsNotTreatedAsExpiredAccountOrRetried() {
        var requests = 0
        val client = WenkuWebCatalogClient(connect = { url -> requests++; Reply(url, status = 403) })
        val web = ApiSessionCookies.empty().merge(listOf("jieqiUserInfo=web-user; Path=/"))
        val error = assertThrows(WebCatalogFailure::class.java) { client.page(1, 1, web) }
        assertEquals("WEB_UNAVAILABLE", error.code)
        assertEquals(1, requests)
    }
    @Test fun phpSessionAloneDoesNotPretendWebsiteLoginSucceeded() {
        val client = WenkuWebCatalogClient(connect = { url -> Reply(url, headers = mapOf("Set-Cookie" to listOf("PHPSESSID=not-authenticated; Path=/"))) })
        val error = assertThrows(WebCatalogFailure::class.java) { client.login("reader", "secret") }
        assertEquals("WEB_LOGIN_FAILED", error.code)
    }
    @Test fun missingAccountRequiresLoginButExistingPhpSessionIsSentToTheServer() {
        var requests = 0
        lateinit var response: Reply
        val client = WenkuWebCatalogClient(connect = { url ->
            requests++; Reply(url).also { response = it }
        })
        val error = assertThrows(WebCatalogFailure::class.java) { client.page(1, 1, null) }
        assertEquals("WEB_LOGIN_REQUIRED", error.code)
        val account = ApiSessionCookies.fromStored("api-session-123456")
        assertEquals("书目", client.page(1, 1, account).html)
        assertEquals("PHPSESSID=api-session-123456", response.getRequestProperty("Cookie"))
        assertEquals(1, requests)
    }
    @Test fun officialRedirectBetweenNetAndCcIsAllowedAndChallengeIsDetected() {
        var requests = 0
        val client = WenkuWebCatalogClient(
            origin = WenkuWebCatalogClient.originFor("cc"),
            connect = { url ->
                requests++
                if (requests == 1) {
                    Reply(url, status = 301, headers = mapOf("Location" to listOf("https://www.wenku8.net/login.php")))
                } else {
                    Reply(
                        url,
                        status = 403,
                        html = "<html><title>Just a moment...</title><div>challenge-platform</div></html>",
                        headers = mapOf("cf-mitigated" to listOf("challenge")),
                    )
                }
            },
        )
        val probe = client.testConnection()
        assertFalse(probe.ok)
        assertTrue(probe.challengeRequired)
        assertEquals(2, requests)
    }
    @Test fun parsesUserDetailAndBookcaseHtmlToLegacyXmlContracts() {
        val web = ApiSessionCookies.empty().merge(listOf("jieqiUserInfo=web-user; Path=/"))
        val client = WenkuWebCatalogClient(connect = { url ->
            when {
                url.path.endsWith("userdetail.php") -> Reply(
                    url,
                    html = "<table><tr><td>用户ID</td><td>1908480</td></tr><tr><td>用户名</td><td>2201280311</td></tr><tr><td>等级</td><td>新手上路</td></tr><tr><td>现有积分</td><td>13</td></tr><tr><td>经验值</td><td>13</td></tr></table>",
                )
                else -> Reply(
                    url,
                    html = "<table><tr><td><a href='/book/2541.htm'>测试轻小说</a></td><td><a href='/novel/2/2541/99100.htm'>第一章</a></td><td>2026-10-01</td><td><a href='bookcase.php?delid=777'>移除</a></td></tr></table>",
                )
            }
        })
        val userXml = client.fetchUserInfoXml(web)
        assertTrue(userXml.contains("<item name=\"uid\">1908480</item>"))
        assertTrue(userXml.contains("<item name=\"uname\">2201280311</item>"))
        val shelf = client.fetchBookcaseXml(web)
        assertTrue(shelf.xml.contains("<book aid=\"2541\" date=\"2026-10-01\">"))
        assertEquals(777, shelf.delIdsByAid[2541])
    }
    @Test fun parsesLiveReadbookcaseAndCheckIdLayout() {
        val web = ApiSessionCookies.empty().merge(listOf("jieqiUserInfo=jieqiUserId%3D1908480%2CjieqiUserName%3D2201280311; Path=/"))
        val html = """
            <table><tr>
              <td><input type="checkbox" name="checkid[]" value="13066825"></td>
              <td><a href="/modules/article/readbookcase.php?aid=3988&amp;bid=13066825">魔法禁书目录</a></td>
              <td><a href="/modules/article/readbookcase.php?aid=3988&amp;bid=13066825&amp;cid=176596">第一卷 序章</a></td>
              <td>2026-12-01</td>
            </tr></table>
        """.trimIndent()
        val client = WenkuWebCatalogClient(connect = { url -> Reply(url, html = html) })
        val shelf = client.fetchBookcaseXml(web)
        assertEquals(13066825, shelf.delIdsByAid[3988])
        assertTrue(shelf.xml.contains("<book aid=\"3988\" date=\"2026-12-01\">"))
        assertTrue(shelf.xml.contains("<name>魔法禁书目录</name>"))
        assertTrue(shelf.xml.contains("<chapter cid=\"176596\">第一卷 序章</chapter>"))
    }
    @Test fun usesBrowserFetchFallbackWhenHttpHitsCloudflare403() {
        val web = ApiSessionCookies.empty().merge(listOf("jieqiUserInfo=jieqiUserId%3D1908480%2CjieqiUserName%3D2201280311; Path=/"))
        var browserCalls = 0
        val client = WenkuWebCatalogClient(
            connect = { url ->
                Reply(
                    url,
                    status = 403,
                    html = "<html><title>Just a moment...</title></html>",
                    headers = mapOf("cf-mitigated" to listOf("challenge")),
                )
            },
            browserFetch = { _, _ ->
                browserCalls++
                WenkuWebCatalogClient.Page(
                    "<table><tr><td>用户ID</td><td>1908480</td></tr><tr><td>用户名</td><td>2201280311</td></tr></table>",
                    web,
                )
            },
        )
        val probe = client.testConnection(web)
        assertTrue(probe.ok)
        val xml = client.fetchUserInfoXml(web)
        assertTrue(xml.contains("<item name=\"uid\">1908480</item>"))
        assertEquals(2, browserCalls)

        val blockedClient = WenkuWebCatalogClient(
            connect = { url -> Reply(url, status = 403, headers = mapOf("cf-mitigated" to listOf("challenge"))) },
            browserFetch = { _, _ -> WenkuWebCatalogClient.Page("<html><title>Just a moment...</title></html>", web) },
        )
        val challengeProbe = blockedClient.testConnection(web)
        assertFalse(challengeProbe.ok)
        assertTrue(challengeProbe.challengeRequired)
    }
    @Test fun decodesJieqiUserInfoCookieWithEntitiesFallback() {
        val web = ApiSessionCookies.empty().merge(
            listOf("jieqiUserInfo=jieqiUserId%3D1908480%2CjieqiUserName%3Dreader8%2CjieqiUserHonor_un%3D%26%23x65B0%3B%26%23x624B%3B; Path=/"),
        )
        val client = WenkuWebCatalogClient(connect = { url -> Reply(url, status = 500) })
        val xml = client.fetchUserInfoXml(web)
        assertTrue(xml.contains("<item name=\"uid\">1908480</item>"))
        assertTrue(xml.contains("<item name=\"uname\">reader8</item>"))
        assertTrue(xml.contains("<item name=\"rank\">新手</item>"))
    }
}

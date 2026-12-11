package com.kitsubooru.kitsu

import android.app.Activity
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import java.io.ByteArrayInputStream
import org.json.JSONObject

/** A visible browser only. The user performs every challenge interaction. */
class SiteVerificationActivity : Activity() {
    private var browser: WebView? = null
    private lateinit var target: Uri
    private lateinit var expectedHost: String
    private var completing = false
    private var generation = 0

    companion object {
        fun validTarget(url: String?, host: String?): Boolean {
            if (url.isNullOrBlank() || host.isNullOrBlank()) return false
            val uri = Uri.parse(url)
            return uri.scheme == "https" && uri.userInfo == null &&
                uri.host?.lowercase() == host && (uri.port == -1 || uri.port == 443) &&
                Regex("^[a-z0-9.-]+$").matches(host) && !host.contains("..")
        }
    }

    @Suppress("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        val night = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
            Configuration.UI_MODE_NIGHT_YES
        setTheme(if (night) android.R.style.Theme_Material_NoActionBar
            else android.R.style.Theme_Material_Light_NoActionBar)
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        setResult(RESULT_CANCELED)
        val url = intent.getStringExtra("url")
        val host = intent.getStringExtra("expectedHost")
        if (!validTarget(url, host)) { finish(); return }
        target = Uri.parse(url)
        expectedHost = host!!
        val root = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        WindowCompat.setDecorFitsSystemWindows(window, false)
        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val safe = insets.getInsets(WindowInsetsCompat.Type.systemBars() or
                WindowInsetsCompat.Type.displayCutout())
            view.setPadding(safe.left, safe.top, safe.right, safe.bottom)
            insets
        }
        val bar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(8, 8, 8, 8)
        }
        root.addView(TextView(this).apply {
            text = expectedHost
            setPadding(16, 16, 16, 0)
            textSize = 18f
        })
        fun button(labelKey: String, action: () -> Unit) {
            bar.addView(Button(this).apply {
                text = intent.getStringExtra(labelKey) ?: ""
                setOnClickListener { action() }
            }, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        }
        button("reloadLabel") { browser?.loadUrl(target.toString()) }
        button("doneLabel") { checkCompleted(manual = true) }
        button("closeLabel") { complete(false) }
        root.addView(bar)
        val progress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal)
        root.addView(progress, LinearLayout.LayoutParams(-1, 4))
        val web = WebView(this)
        browser = web
        root.addView(web, LinearLayout.LayoutParams(-1, 0, 1f))
        setContentView(root)
        ViewCompat.requestApplyInsets(root)
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            cacheMode = WebSettings.LOAD_NO_CACHE
            setSupportMultipleWindows(false)
            saveFormData = false
        }
        web.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView, value: Int) {
                progress.progress = value
                progress.visibility = if (value == 100) View.GONE else View.VISIBLE
            }
        }
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
                if (request.isForMainFrame) !allowedNavigation(request.url)
                else !allowedResource(request.url)

            @Deprecated("Needed for older WebViews")
            override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean =
                !allowedNavigation(Uri.parse(url))

            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? =
                if (if (request.isForMainFrame) allowedNavigation(request.url)
                    else allowedResource(request.url)) null else
                    WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(byteArrayOf()))

            override fun onPageStarted(view: WebView, url: String?, favicon: android.graphics.Bitmap?) {
                generation++
            }

            override fun onPageFinished(view: WebView, url: String?) { checkCompleted(manual = false) }
            // Default SSL handling cancels errors; never override to proceed.
        }
        val cookies = CookieManager.getInstance()
        cookies.setAcceptCookie(true)
        cookies.setAcceptThirdPartyCookies(web, true)
        // Start clean; only the exported secure session is retained afterwards.
        cookies.removeAllCookies {
            if (!isFinishing && !completing) web.loadUrl(target.toString())
        }
    }

    private fun allowedResource(uri: Uri): Boolean = when (uri.scheme?.lowercase()) {
        "https" -> uri.userInfo == null
        "data", "blob" -> true
        else -> false
    }

    private fun allowedNavigation(uri: Uri): Boolean {
        val host = uri.host?.lowercase() ?: return false
        // Anchor at the configured host, never infer an eTLD by splitting labels
        // (which would incorrectly broaden sites hosted under e.g. co.uk).
        val site = expectedHost.removePrefix("www.")
        return uri.scheme == "https" && uri.userInfo == null &&
            (uri.port == -1 || uri.port == 443) &&
            (host == site || host.endsWith(".$site") || host == "challenges.cloudflare.com")
    }

    private fun atTarget(): Boolean {
        val url = browser?.url ?: return false
        val uri = Uri.parse(url)
        val site = expectedHost.removePrefix("www.")
        if (uri.scheme != "https" || uri.userInfo != null ||
            (uri.port != -1 && uri.port != 443) ||
            uri.host?.lowercase() !in setOf(site, "www.$site")) return false
        return uri.path == target.path && uri.getQueryParameter("page") == "post" &&
            uri.getQueryParameter("s") == "view" &&
            uri.getQueryParameter("id") == target.getQueryParameter("id")
    }

    private fun checkCompleted(manual: Boolean) {
        if (completing || !atTarget()) return
        val currentGeneration = generation
        // Read-only DOM inspection. No input, clicking, solving or challenge JS.
        browser?.evaluateJavascript(
            """(() => {
                const sidebar = document.getElementById('tag-sidebar');
                const challenge = !!document.querySelector(
                    '#challenge-form, .cf-turnstile, #cf-challenge-running, #challenge-running, iframe[src*="challenges.cloudflare.com"]'
                ) || /just a moment|checking your browser|attention required/i.test(document.title);
                const categories = {};
                if (sidebar && !challenge) {
                    sidebar.querySelectorAll('li').forEach(li => {
                        const type = Array.from(li.classList).map(c =>
                            /^tag-type-(artist|character|copyright|general|metadata|meta)$/.exec(c)
                        ).find(Boolean);
                        if (!type) return;
                        for (const a of li.querySelectorAll('a')) {
                            const text = a.textContent.trim();
                            if (!text || ['?', '+', '-'].includes(text) || /^\d+$/.test(text)) continue;
                            let name = text;
                            try {
                                const link = new URL(a.getAttribute('href'), location.href);
                                if (['wiki', 'account', 'user'].includes(link.searchParams.get('page')) ||
                                    /(?:^|\/)(wiki|account|user)(?:\/|$)/i.test(link.pathname)) continue;
                                name = link.searchParams.get('tags') || text;
                            } catch (_) {}
                            name = name.trim().replace(/\s+/g, '_').toLowerCase();
                            if (name) categories[name] = type[1] === 'metadata' ? 'meta' : type[1];
                            break;
                        }
                    });
                }
                let stats = document.getElementById('stats');
                let statistics = stats ? stats.textContent : '';
                if (!statistics) {
                    const heading = Array.from(document.querySelectorAll('h1,h2,h3,h4,h5,h6'))
                        .find(h => h.textContent.trim().toLowerCase() === 'statistics');
                    for (let node = heading && heading.nextElementSibling; node; node = node.nextElementSibling) {
                        if (/^H[1-6]$/.test(node.tagName)) break;
                        statistics += ' ' + node.textContent;
                    }
                }
                const rating = /\bRating\s*:\s*(Safe|General|Sensitive|Questionable|Explicit)\b/i.exec(statistics);
                return {clean: !challenge && document.readyState === 'complete',
                    sidebar: !!sidebar, pageTagCategories: categories,
                    pageRating: rating ? rating[1].toLowerCase() : null};
            })()""".trimIndent()
        ) { raw ->
            if (completing || currentGeneration != generation || !atTarget()) return@evaluateJavascript
            val page = try { JSONObject(raw) } catch (_: Exception) { return@evaluateJavascript }
            if (!page.optBoolean("clean") || (!manual && !page.optBoolean("sidebar"))) return@evaluateJavascript
            val agent = browser?.settings?.userAgentString
            if (agent.isNullOrBlank()) return@evaluateJavascript
            val jar = CookieManager.getInstance()
            jar.flush()
            val merged = linkedMapOf<String, String>()
            // Prefer cookies from the current URL if the same name is present.
            for (cookieUrl in listOf("https://$expectedHost/", target.toString(), browser?.url)) {
                if (cookieUrl == null) continue
                for (part in (jar.getCookie(cookieUrl) ?: "").split(';')) {
                    val equal = part.indexOf('=')
                    if (equal > 0) {
                        val name = part.substring(0, equal).trim()
                        val value = part.substring(equal + 1).trim()
                        if (name.isNotEmpty() && !part.contains(Regex("[\\r\\n\\x00]"))) merged[name] = value
                    }
                }
            }
            val cookie = merged.entries.joinToString("; ") { "${it.key}=${it.value}" }
            complete(true, cookie, agent,
                if (page.optBoolean("sidebar")) page.optJSONObject("pageTagCategories") else null,
                if (page.optBoolean("sidebar")) page.optString("pageRating").takeUnless { it == "null" || it.isBlank() } else null)
        }
    }

    private fun complete(verified: Boolean, cookie: String? = null, agent: String? = null,
                         categories: JSONObject? = null, rating: String? = null) {
        if (completing) return
        completing = true
        browser?.stopLoading()
        val result = Intent().putExtra("verified", verified)
        if (verified) result.putExtra("cookie", cookie).putExtra("userAgent", agent)
            .putExtra("pageTagCategories", categories?.toString()).putExtra("pageRating", rating)
        // Scrub browser state before returning; the retained session is written
        // only to FlutterSecureStorage, never app databases or backups.
        CookieManager.getInstance().removeAllCookies {
            CookieManager.getInstance().flush()
            WebStorage.getInstance().deleteAllData()
            browser?.clearCache(true)
            browser?.clearHistory()
            setResult(if (verified) RESULT_OK else RESULT_CANCELED, result)
            finish()
        }
    }

    @Deprecated("Activity back dispatch")
    override fun onBackPressed() { complete(false) }

    override fun onDestroy() {
        browser?.let {
            (it.parent as? LinearLayout)?.removeView(it)
            it.stopLoading()
            it.clearCache(true)
            it.destroy()
        }
        browser = null
        CookieManager.getInstance().removeAllCookies(null)
        WebStorage.getInstance().deleteAllData()
        super.onDestroy()
    }
}

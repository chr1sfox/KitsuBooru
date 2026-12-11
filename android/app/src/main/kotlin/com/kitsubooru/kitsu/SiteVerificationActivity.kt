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
import java.io.ByteArrayInputStream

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
        button("doneLabel") { checkCompleted() }
        button("closeLabel") { complete(false) }
        root.addView(bar)
        val progress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal)
        root.addView(progress, LinearLayout.LayoutParams(-1, 4))
        val web = WebView(this)
        browser = web
        root.addView(web, LinearLayout.LayoutParams(-1, 0, 1f))
        setContentView(root)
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
                if (request.isForMainFrame) !validTarget(request.url.toString(), expectedHost)
                else !allowedResource(request.url)

            @Deprecated("Needed for older WebViews")
            override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean =
                !validTarget(url, expectedHost)

            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? =
                if (if (request.isForMainFrame) validTarget(request.url.toString(), expectedHost)
                    else allowedResource(request.url)) null else
                    WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(byteArrayOf()))

            override fun onPageStarted(view: WebView, url: String?, favicon: android.graphics.Bitmap?) {
                generation++
            }

            override fun onPageFinished(view: WebView, url: String?) { checkCompleted() }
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

    private fun allowedResource(uri: Uri): Boolean =
        uri.scheme == "https" && uri.userInfo == null && (uri.port == -1 || uri.port == 443) &&
            (uri.host?.lowercase() == expectedHost || uri.host == "challenges.cloudflare.com")

    private fun atTarget(): Boolean {
        val url = browser?.url ?: return false
        if (!validTarget(url, expectedHost)) return false
        val uri = Uri.parse(url)
        return uri.path == target.path && uri.getQueryParameter("page") == "post" &&
            uri.getQueryParameter("s") == "view" &&
            uri.getQueryParameter("id") == target.getQueryParameter("id")
    }

    private fun checkCompleted() {
        if (completing || !atTarget()) return
        val currentGeneration = generation
        // Read-only DOM inspection. No input, clicking, solving or challenge JS.
        browser?.evaluateJavascript(
            "Boolean(document.getElementById('tag-sidebar') && !document.querySelector('#challenge-form, .cf-turnstile, #cf-challenge-running'))"
        ) { clean ->
            if (!completing && currentGeneration == generation && clean == "true" && atTarget()) {
                val cookie = CookieManager.getInstance().getCookie(target.toString())
                val agent = browser?.settings?.userAgentString
                if (!cookie.isNullOrBlank() && !agent.isNullOrBlank()) complete(true, cookie, agent)
            }
        }
    }

    private fun complete(verified: Boolean, cookie: String? = null, agent: String? = null) {
        if (completing) return
        completing = true
        browser?.stopLoading()
        val result = Intent().putExtra("verified", verified)
        if (verified) result.putExtra("cookie", cookie).putExtra("userAgent", agent)
        // Do not flush the WebView cookie jar to disk. Scrub browser state before
        // returning; the durable copy is written only to FlutterSecureStorage.
        CookieManager.getInstance().removeAllCookies {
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

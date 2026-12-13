package com.kitsubooru.kitsu

import android.Manifest
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.pm.PackageManager
import android.content.ContentValues
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.graphics.Color
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import android.provider.DocumentsContract
import androidx.core.view.WindowCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterFragmentActivity
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException

class MainActivity: FlutterFragmentActivity() {
    private var biometricPromptActive = false
    private var flagSecureEnabled = false
    private var recentsPrivacyEnabled = false
    private val channelName = "com.kitsubooru.kitsu/media_store"
    private val folderRequestCode = 8322
    private var folderResult: MethodChannel.Result? = null

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
    }

    private fun applyWindowSecurity(inBackground: Boolean = false) {
        val forceSecure = flagSecureEnabled ||
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU &&
                recentsPrivacyEnabled &&
                inBackground)
        if (forceSecure) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!flagSecureEnabled && !recentsPrivacyEnabled)
        }
    }

    override fun onPause() {
        if (recentsPrivacyEnabled && !biometricPromptActive) {
            applyWindowSecurity(inBackground = true)
        }
        super.onPause()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus && recentsPrivacyEnabled && !biometricPromptActive) {
            applyWindowSecurity(inBackground = true)
        } else if (hasFocus) {
            applyWindowSecurity(inBackground = false)
        }
    }

    override fun onResume() {
        super.onResume()
        applyWindowSecurity(inBackground = false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "com.kitsubooru.kitsu/site_verification")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDefaultUserAgent" -> {
                        try {
                            result.success(android.webkit.WebSettings.getDefaultUserAgent(this))
                        } catch (_: Exception) {
                            result.error("WEBVIEW_UNAVAILABLE", "WebView unavailable", null)
                        }
                    }
                    "getCookies" -> {
                        try {
                            val urls = call.argument<List<String>>("urls")
                            require(!urls.isNullOrEmpty())
                            val targets = urls.map { url ->
                                Uri.parse(url).also { uri ->
                                    require(uri.scheme == "https" && !uri.host.isNullOrBlank() &&
                                        uri.userInfo == null && (uri.port == -1 || uri.port == 443))
                                }
                            }
                            val manager = android.webkit.CookieManager.getInstance()
                            manager.flush()
                            // Native getCookie includes HttpOnly cookies. Never log the jar.
                            val merged = linkedMapOf<String, String>()
                            for (uri in targets) {
                                for (part in (manager.getCookie(uri.toString()) ?: "").split(';')) {
                                    val pair = part.trim()
                                    val separator = pair.indexOf('=')
                                    if (separator > 0) merged.putIfAbsent(pair.substring(0, separator), pair)
                                }
                            }
                            result.success(merged.values.joinToString("; "))
                        } catch (_: Exception) {
                            result.error("COOKIE_READ_FAILED", "Unable to read site cookies", null)
                        }
                    }
                    "clearWebCookies" -> android.webkit.CookieManager.getInstance().removeAllCookies {
                        android.webkit.WebStorage.getInstance().deleteAllData()
                        android.webkit.CookieManager.getInstance().flush()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(messenger, "com.kitsubooru.kitsu/privacy")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setFlagSecure" -> runOnUiThread {
                        flagSecureEnabled = call.argument<Boolean>("enabled") == true
                        applyWindowSecurity(inBackground = false)
                        result.success(true)
                    }
                    "setRecentsPrivacy" -> runOnUiThread {
                        recentsPrivacyEnabled = call.argument<Boolean>("enabled") == true
                        applyWindowSecurity(inBackground = false)
                        result.success(true)
                    }
                    "canCheckBiometrics" -> {
                        val authenticators = BiometricManager.Authenticators.BIOMETRIC_STRONG or
                            BiometricManager.Authenticators.BIOMETRIC_WEAK
                        result.success(BiometricManager.from(this).canAuthenticate(authenticators) ==
                            BiometricManager.BIOMETRIC_SUCCESS)
                    }
                    "authenticateBiometric" -> runOnUiThread {
                        if (biometricPromptActive) {
                            result.success(false)
                        } else {
                            biometricPromptActive = true
                            var replied = false
                            fun finish(authenticated: Boolean) {
                                if (!replied) {
                                    replied = true
                                    biometricPromptActive = false
                                    result.success(authenticated)
                                }
                            }
                            try {
                                val callback = object : BiometricPrompt.AuthenticationCallback() {
                                    override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                                        finish(true)
                                    }
                                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                                        finish(false)
                                    }
                                }
                                val info = BiometricPrompt.PromptInfo.Builder()
                                    .setTitle(call.argument<String>("title") ?: "")
                                    .setNegativeButtonText(call.argument<String>("negativeText") ?: "")
                                    .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG or
                                        BiometricManager.Authenticators.BIOMETRIC_WEAK)
                                call.argument<String>("subtitle")?.takeIf { it.isNotBlank() }?.let { info.setSubtitle(it) }
                                BiometricPrompt(this, ContextCompat.getMainExecutor(this), callback).authenticate(info.build())
                            } catch (_: Exception) {
                                finish(false)
                            }
                        }
                    }
                    "canAuthenticateDeviceCredential" -> {
                        val available = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            val authenticators = BiometricManager.Authenticators.BIOMETRIC_STRONG or
                                BiometricManager.Authenticators.BIOMETRIC_WEAK or
                                BiometricManager.Authenticators.DEVICE_CREDENTIAL
                            BiometricManager.from(this).canAuthenticate(authenticators) ==
                                BiometricManager.BIOMETRIC_SUCCESS
                        } else {
                            val km = getSystemService(KEYGUARD_SERVICE) as? KeyguardManager
                            km?.isDeviceSecure == true
                        }
                        result.success(available)
                    }
                    "authenticateDeviceCredential" -> runOnUiThread {
                        if (biometricPromptActive) {
                            result.success(false)
                        } else {
                            biometricPromptActive = true
                            var replied = false
                            fun finish(authenticated: Boolean) {
                                if (!replied) {
                                    replied = true
                                    biometricPromptActive = false
                                    result.success(authenticated)
                                }
                            }
                            try {
                                val callback = object : BiometricPrompt.AuthenticationCallback() {
                                    override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                                        finish(true)
                                    }
                                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                                        finish(false)
                                    }
                                }
                                val builder = BiometricPrompt.PromptInfo.Builder()
                                    .setTitle(call.argument<String>("title") ?: "")
                                call.argument<String>("subtitle")?.takeIf { it.isNotBlank() }?.let { builder.setSubtitle(it) }
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                    builder.setAllowedAuthenticators(
                                        BiometricManager.Authenticators.BIOMETRIC_STRONG or
                                            BiometricManager.Authenticators.BIOMETRIC_WEAK or
                                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    builder.setDeviceCredentialAllowed(true)
                                }
                                BiometricPrompt(this, ContextCompat.getMainExecutor(this), callback).authenticate(builder.build())
                            } catch (_: Exception) {
                                finish(false)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(messenger, "com.kitsubooru.kitsu/dynamic_color")
            .setMethodCallHandler { call, result ->
                if (call.method != "getDynamicSeedColors") {
                    result.notImplemented()
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val colors = mutableMapOf<String, Any>(
                        "supported" to true,
                        "accent1" to applicationContext.getColor(android.R.color.system_accent1_500),
                        "accent2" to applicationContext.getColor(android.R.color.system_accent2_500),
                        "accent3" to applicationContext.getColor(android.R.color.system_accent3_500),
                        "neutral1" to applicationContext.getColor(android.R.color.system_neutral1_500),
                        "neutral2" to applicationContext.getColor(android.R.color.system_neutral2_500)
                    )
                    // Android 14 exposes the user's final style and contrast choices.
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        runCatching {
                            val light = mutableMapOf<String, Int>()
                            val dark = mutableMapOf<String, Int>()
                            fun role(name: String, lightId: Int, darkId: Int = lightId) {
                                light[name] = applicationContext.getColor(lightId)
                                dark[name] = applicationContext.getColor(darkId)
                            }
                            role("primary", android.R.color.system_primary_light, android.R.color.system_primary_dark)
                            role("onPrimary", android.R.color.system_on_primary_light, android.R.color.system_on_primary_dark)
                            role("primaryContainer", android.R.color.system_primary_container_light, android.R.color.system_primary_container_dark)
                            role("onPrimaryContainer", android.R.color.system_on_primary_container_light, android.R.color.system_on_primary_container_dark)
                            role("secondary", android.R.color.system_secondary_light, android.R.color.system_secondary_dark)
                            role("onSecondary", android.R.color.system_on_secondary_light, android.R.color.system_on_secondary_dark)
                            role("secondaryContainer", android.R.color.system_secondary_container_light, android.R.color.system_secondary_container_dark)
                            role("onSecondaryContainer", android.R.color.system_on_secondary_container_light, android.R.color.system_on_secondary_container_dark)
                            role("tertiary", android.R.color.system_tertiary_light, android.R.color.system_tertiary_dark)
                            role("onTertiary", android.R.color.system_on_tertiary_light, android.R.color.system_on_tertiary_dark)
                            role("tertiaryContainer", android.R.color.system_tertiary_container_light, android.R.color.system_tertiary_container_dark)
                            role("onTertiaryContainer", android.R.color.system_on_tertiary_container_light, android.R.color.system_on_tertiary_container_dark)
                            role("surface", android.R.color.system_surface_light, android.R.color.system_surface_dark)
                            role("onSurface", android.R.color.system_on_surface_light, android.R.color.system_on_surface_dark)
                            role("onSurfaceVariant", android.R.color.system_on_surface_variant_light, android.R.color.system_on_surface_variant_dark)
                            role("surfaceDim", android.R.color.system_surface_dim_light, android.R.color.system_surface_dim_dark)
                            role("surfaceBright", android.R.color.system_surface_bright_light, android.R.color.system_surface_bright_dark)
                            role("surfaceContainerLowest", android.R.color.system_surface_container_lowest_light, android.R.color.system_surface_container_lowest_dark)
                            role("surfaceContainerLow", android.R.color.system_surface_container_low_light, android.R.color.system_surface_container_low_dark)
                            role("surfaceContainer", android.R.color.system_surface_container_light, android.R.color.system_surface_container_dark)
                            role("surfaceContainerHigh", android.R.color.system_surface_container_high_light, android.R.color.system_surface_container_high_dark)
                            role("surfaceContainerHighest", android.R.color.system_surface_container_highest_light, android.R.color.system_surface_container_highest_dark)
                            role("outline", android.R.color.system_outline_light, android.R.color.system_outline_dark)
                            role("outlineVariant", android.R.color.system_outline_variant_light, android.R.color.system_outline_variant_dark)
                            role("error", android.R.color.system_error_light, android.R.color.system_error_dark)
                            role("onError", android.R.color.system_on_error_light, android.R.color.system_on_error_dark)
                            role("errorContainer", android.R.color.system_error_container_light, android.R.color.system_error_container_dark)
                            role("onErrorContainer", android.R.color.system_on_error_container_light, android.R.color.system_on_error_container_dark)
                            role("primaryFixed", android.R.color.system_primary_fixed)
                            role("primaryFixedDim", android.R.color.system_primary_fixed_dim)
                            role("onPrimaryFixed", android.R.color.system_on_primary_fixed)
                            role("onPrimaryFixedVariant", android.R.color.system_on_primary_fixed_variant)
                            role("secondaryFixed", android.R.color.system_secondary_fixed)
                            role("secondaryFixedDim", android.R.color.system_secondary_fixed_dim)
                            role("onSecondaryFixed", android.R.color.system_on_secondary_fixed)
                            role("onSecondaryFixedVariant", android.R.color.system_on_secondary_fixed_variant)
                            role("tertiaryFixed", android.R.color.system_tertiary_fixed)
                            role("tertiaryFixedDim", android.R.color.system_tertiary_fixed_dim)
                            role("onTertiaryFixed", android.R.color.system_on_tertiary_fixed)
                            role("onTertiaryFixedVariant", android.R.color.system_on_tertiary_fixed_variant)
                            colors["light"] = light
                            colors["dark"] = dark
                        }
                    }
                    result.success(colors)
                } else {
                    result.success(mapOf("supported" to false))
                }
            }
        MethodChannel(messenger, "com.kitsubooru.kitsu/download_notifications")
            .setMethodCallHandler { call, result ->
                try {
                    if (call.method == "requestPermission" && requestDownloadPermission(result)) {
                        return@setMethodCallHandler
                    }
                    handleNotification(call)
                    result.success(null)
                } catch (_: Exception) {
                    // Notifications are optional and must never interrupt a download.
                    result.success(null)
                }
            }
        MethodChannel(messenger, channelName, StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            try {
                if (call.method == "pickDownloadFolder") {
                    runOnUiThread { pickDownloadFolder(result) }
                    return@setMethodCallHandler
                }
                if (call.method == "openSavedFile") {
                    // Resolve/copy legacy files off the UI thread, then launch directly.
                    // resolveActivity can give false negatives with package visibility.
                    val uri = savedFileUri(call)
                    val mime = call.argument<String>("mimeType")
                        ?: contentResolver.getType(uri) ?: "*/*"
                    runOnUiThread {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, mime)
                                clipData = ClipData.newRawUri("", uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: ActivityNotFoundException) {
                            result.success(false)
                        } catch (_: Exception) {
                            result.error("OPEN_FILE_ERROR", "Unable to open saved file.", null)
                        }
                    }
                    return@setMethodCallHandler
                }
                val value: Any? = when (call.method) {
                    "existsInSafTree" -> existsInSafTree(call)
                    "saveFileToSafTree" -> saveFileToSafTree(call)
                    "fileExists" -> fileExists(call.argument<String>("relativeFolder") ?: "", call.argument<String>("fileName") ?: "", call.argument<Boolean>("isVideo") ?: false)
                    "saveFileToMediaStore" -> saveFile(call)
                    "getAvailableSpaceBytes" -> availableSpace()
                    "isWifiConnection" -> isWifiConnection()
                    else -> { runOnUiThread { result.notImplemented() }; return@setMethodCallHandler }
                }
                runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                // Never expose platform exception messages, paths or channel arguments.
                runOnUiThread { result.error("MEDIA_STORE_ERROR", "Unable to save media file.", null) }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun pickDownloadFolder(result: MethodChannel.Result) {
        if (folderResult != null) {
            result.error("FOLDER_PICKER_BUSY", "Folder picker already open.", null)
            return
        }
        folderResult = result
        try {
            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            ), folderRequestCode)
        } catch (_: Exception) {
            folderResult = null
            result.error("FOLDER_PICKER_ERROR", "Unable to choose folder.", null)
        }
    }

    @Deprecated("Required by FlutterActivity's activity result forwarding")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != folderRequestCode) return
        val result = folderResult ?: return
        folderResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }
        try {
            val uri = data.data!!
            require(uri.scheme == "content" && DocumentsContract.isTreeUri(uri))
            val modes = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            require(data.flags and modes == modes)
            contentResolver.takePersistableUriPermission(uri, modes)
            val document = DocumentsContract.buildDocumentUriUsingTree(uri, DocumentsContract.getTreeDocumentId(uri))
            // Providers can be remote; query their display name off the UI thread.
            Thread {
                val label = try {
                    contentResolver.query(document, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
                        ?.use { if (it.moveToFirst()) it.getString(0) else null }
                } catch (_: Exception) { null }
                runOnUiThread { result.success(mapOf("uri" to uri.toString(), "displayName" to (label ?: ""))) }
            }.start()
        } catch (_: Exception) {
            result.error("FOLDER_PERMISSION_ERROR", "Unable to retain folder access.", null)
        }
    }

    private fun safTree(call: MethodCall): Uri {
        val uri = Uri.parse(call.argument<String>("treeUri") ?: throw IOException("Missing tree"))
        require(uri.scheme == "content" && DocumentsContract.isTreeUri(uri))
        return uri
    }

    private fun safeFileName(name: String): String {
        require(name.isNotBlank() && name != "." && name != ".." &&
            !name.contains('/') && !name.contains('\\') && !name.contains('\u0000'))
        return name
    }

    private fun existsInSafTree(call: MethodCall): Boolean {
        val tree = safTree(call)
        val name = safeFileName(call.argument<String>("fileName") ?: throw IOException("Missing name"))
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        return contentResolver.query(children, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                var found = false
                while (cursor.moveToNext()) { if (cursor.getString(0) == name) { found = true; break } }
                found
            } ?: throw IOException("Folder unavailable")
    }

    private fun saveFileToSafTree(call: MethodCall): String {
        val tree = safTree(call)
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val name = safeFileName(call.argument<String>("fileName") ?: throw IOException("Missing name"))
        val mime = mimeForName(name) ?: call.argument<String>("mimeType") ?: "application/octet-stream"
        val temp = File(call.argument<String>("tempFilePath") ?: throw IOException("Missing temp")).canonicalFile
        require(temp.isFile && (listOf(cacheDir) + externalCacheDirs.filterNotNull()).any {
            temp.path.startsWith(it.canonicalPath + File.separator)
        })
        val created = mutableListOf<Uri>()
        try {
            val document = DocumentsContract.createDocument(contentResolver, parent, mime, name)
                ?: throw IOException("Document creation failed")
            created.add(document)
            contentResolver.openOutputStream(document, "w")?.use { copyChunks(temp, it) }
                ?: throw IOException("Document stream unavailable")
            val sideName = call.argument<String>("sidecarFileName")
            val sideContent = call.argument<String>("sidecarContent")
            if (!sideName.isNullOrBlank() && sideContent != null) {
                val side = DocumentsContract.createDocument(contentResolver, parent,
                    if (sideName.endsWith(".json")) "application/json" else "text/plain", safeFileName(sideName))
                    ?: throw IOException("Sidecar creation failed")
                created.add(side)
                contentResolver.openOutputStream(side, "w")?.use { it.write(sideContent.toByteArray(Charsets.UTF_8)) }
                    ?: throw IOException("Sidecar stream unavailable")
            }
            return document.toString()
        } catch (error: Exception) {
            created.reversed().forEach { try { DocumentsContract.deleteDocument(contentResolver, it) } catch (_: Exception) {} }
            throw error
        }
    }

    private fun savedFileUri(call: MethodCall): Uri {
        val raw = call.argument<String>("contentUri")
        val parsed = raw?.let { Uri.parse(it) }
        if (parsed?.scheme == "content") return parsed
        val path = call.argument<String>("filePath") ?: parsed?.takeIf { it.scheme == "file" }?.path
            ?: throw IOException("Missing saved file")
        val file = File(path).canonicalFile
        val root = getExternalFilesDir(null)?.canonicalFile ?: throw IOException("Storage unavailable")
        require(file.isFile && file.path.startsWith(root.path + File.separator))
        // Reuse share_plus's existing, narrowly scoped cache FileProvider on
        // Android 9 and earlier. Never expose a file:// URI to another app.
        val shared = File(cacheDir, "share_plus/kitsu_open/${file.path.hashCode()}/${file.name}")
        shared.parentFile?.mkdirs()
        if (!shared.isFile || shared.length() != file.length() || shared.lastModified() != file.lastModified()) {
            FileOutputStream(shared).use { copyChunks(file, it) }
            shared.setLastModified(file.lastModified())
        }
        return FileProvider.getUriForFile(this, "$packageName.flutter.share_provider", shared)
    }

    private var notificationPermissionResult: MethodChannel.Result? = null

    private fun requestDownloadPermission(result: MethodChannel.Result): Boolean {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED ||
            getPreferences(MODE_PRIVATE).getBoolean("download_notifications_requested", false)) return false

        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 8321)
        notificationPermissionResult = result
        getPreferences(MODE_PRIVATE).edit().putBoolean("download_notifications_requested", true).apply()
        return true
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 8321) {
            val result = notificationPermissionResult
            notificationPermissionResult = null
            result?.success(null)
        }
    }

    private fun handleNotification(call: MethodCall) {
        if (call.method == "syncBackgroundService") {
            val active = call.argument<Boolean>("active") ?: false
            if (!active) {
                try {
                    stopService(Intent(this, DownloadForegroundService::class.java))
                } catch (_: Exception) {
                    // Service already stopped or unavailable.
                }
                return
            }
            val intent = Intent(this, DownloadForegroundService::class.java).apply {
                action = DownloadForegroundService.ACTION_UPDATE
                putExtra(DownloadForegroundService.EXTRA_TITLE, call.argument<String>("title") ?: "Kitsu")
                putExtra(DownloadForegroundService.EXTRA_BODY, call.argument<String>("body") ?: "")
                putExtra(DownloadForegroundService.EXTRA_PROGRESS, call.argument<Int>("progress") ?: 0)
                putExtra(DownloadForegroundService.EXTRA_MAX, call.argument<Int>("max") ?: 100)
                putExtra(DownloadForegroundService.EXTRA_INDETERMINATE, call.argument<Boolean>("indeterminate") ?: true)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(intent)
                } else {
                    startService(intent)
                }
            } catch (_: Exception) {
                // On Android 12+ background start restrictions, degrade gracefully without crashing.
            }
            return
        }
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val id = call.argument<Int>("id") ?: return
        if (call.method == "cancel") { manager.cancel(id); return }
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val russian = resources.configuration.locales[0].language == "ru"
            manager.createNotificationChannel(NotificationChannel("kitsu_downloads", if (russian) "\u0417\u0430\u0433\u0440\u0443\u0437\u043a\u0438" else "Downloads", NotificationManager.IMPORTANCE_LOW))
            manager.createNotificationChannel(NotificationChannel("kitsu_downloads_done", if (russian) "\u0417\u0430\u0432\u0435\u0440\u0448\u0451\u043d\u043d\u044b\u0435 \u0437\u0430\u0433\u0440\u0443\u0437\u043a\u0438" else "Finished downloads", NotificationManager.IMPORTANCE_DEFAULT))
        }
        val progress = call.method == "showProgress"
        if (!progress && call.method != "showCompleted" && call.method != "showFailed") return
        val channel = if (progress) "kitsu_downloads" else "kitsu_downloads_done"
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, channel) else Notification.Builder(this)
        builder.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(call.argument<String>("title") ?: "Kitsu")
            .setContentText(call.argument<String>("body") ?: "")
            .setOngoing(progress).setOnlyAlertOnce(true).setAutoCancel(!progress)
        if (progress) {
            builder.setProgress(call.argument<Int>("max") ?: 100, call.argument<Int>("progress") ?: 0, call.argument<Boolean>("indeterminate") ?: true)
        } else {
            manager.cancel(id)
            val raw = call.argument<String>("contentUri")
            val uri = raw?.let { Uri.parse(it) }?.takeIf { it.scheme == "content" }
            val view = uri?.let { Intent(Intent.ACTION_VIEW).setDataAndType(it, contentResolver.getType(it) ?: "*/*").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            val intent = if (view != null && view.resolveActivity(packageManager) != null) view else Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            builder.setContentIntent(PendingIntent.getActivity(this, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }
        manager.notify(id, builder.build())
    }

    private fun collection(folder: String, isVideo: Boolean): Uri {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            if (isDownloadsFolder(folder)) MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            else if (isVideo) MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) else MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else if (isVideo) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
    }

    private fun fileExists(folder: String, name: String, isVideo: Boolean): Boolean {
        val projection = arrayOf(MediaStore.MediaColumns._ID)
        val selection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} = ?" else "${MediaStore.MediaColumns.DISPLAY_NAME} = ?"
        val args = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) arrayOf(normalizeFolder(folder, isVideo), name) else arrayOf(name)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return legacyFile(folder, name, isVideo).exists()
        return contentResolver.query(collection(folder, isVideo), projection, selection, args, null)?.use { it.moveToFirst() } ?: false
    }

    private fun saveFile(call: MethodCall): String {
        val tempPath = call.argument<String>("tempFilePath") ?: throw IOException("Missing temporary file")
        var folder = call.argument<String>("relativeFolder") ?: "Kitsu"
        val name = call.argument<String>("fileName") ?: throw IOException("Missing file name")
        val mime = mimeForName(name) ?: call.argument<String>("mimeType") ?: "application/octet-stream"
        val video = mime.startsWith("video/")
        if (!mime.startsWith("image/") && !video) {
            folder = "Download/" + stripMediaRoot(folder)
        }
        val temp = File(tempPath)
        if (!temp.isFile) throw IOException("Temporary file unavailable")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, normalizeFolder(folder, video))
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(collection(folder, video), values) ?: throw IOException("MediaStore insert failed")
            try {
                contentResolver.openOutputStream(uri, "w")?.use { out -> copyChunks(temp, out) } ?: throw IOException("MediaStore stream unavailable")
                val commit = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                if (contentResolver.update(uri, commit, null, null) <= 0) throw IOException("MediaStore commit failed")
                val sideName = call.argument<String>("sidecarFileName")
                val sideContent = call.argument<String>("sidecarContent")
                if (!sideName.isNullOrBlank() && sideContent != null) saveSidecar(folder, sideName, sideContent)
                return uri.toString()
            } catch (error: Exception) {
                contentResolver.delete(uri, null, null)
                throw error
            }
        }
        val destination = legacyFile(folder, name, video)
        destination.parentFile?.mkdirs()
        try {
            FileInputStream(temp).use { input -> FileOutputStream(destination).use { output -> copyChunks(input, output) } }
            val sideName = call.argument<String>("sidecarFileName")
            val sideContent = call.argument<String>("sidecarContent")
            if (!sideName.isNullOrBlank() && sideContent != null) File(destination.parentFile, sideName).writeText(sideContent, Charsets.UTF_8)
            return Uri.fromFile(destination).toString()
        } catch (error: Exception) {
            destination.delete()
            throw error
        }
    }

    @android.annotation.TargetApi(Build.VERSION_CODES.Q)
    private fun saveSidecar(folder: String, name: String, content: String) {
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, if (name.endsWith(".json")) "application/json" else "text/plain")
            // Non-media metadata belongs in Downloads, not Pictures/Movies.
            put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/" + stripMediaRoot(folder) + "/")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values) ?: throw IOException("Sidecar insert failed")
        try {
            contentResolver.openOutputStream(uri, "w")?.use { it.write(content.toByteArray(Charsets.UTF_8)) } ?: throw IOException("Sidecar stream unavailable")
            val commit = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            if (contentResolver.update(uri, commit, null, null) <= 0) throw IOException("Sidecar commit failed")
        } catch (error: Exception) { contentResolver.delete(uri, null, null); throw error }
    }

    private fun normalizeFolder(folder: String, isVideo: Boolean): String {
        val root = if (isDownloadsFolder(folder)) "Download" else if (isVideo) "Movies" else "Pictures"
        val cleaned = folder.replace('\\', '/').split('/').filter { it.isNotBlank() && it != "." && it != ".." }
        val relative = if (cleaned.firstOrNull() in listOf("Pictures", "Movies", "Download", "Downloads")) cleaned.drop(1) else cleaned
        return (listOf(root) + relative).joinToString("/").trimEnd('/') + "/"
    }

    private fun legacyFile(folder: String, name: String, isVideo: Boolean): File {
        // Android 9 and earlier use app-owned external storage without broad permissions.
        val root = getExternalFilesDir(if (isDownloadsFolder(folder)) Environment.DIRECTORY_DOWNLOADS else if (isVideo) Environment.DIRECTORY_MOVIES else Environment.DIRECTORY_PICTURES) ?: throw IOException("Storage unavailable")
        val safeParts = folder.replace('\\', '/').split('/').filter { it.isNotBlank() && it != "." && it != ".." && it != "Pictures" && it != "Movies" && it != "Download" && it != "Downloads" }
        return File(File(root, safeParts.joinToString(File.separator)), name)
    }

    private fun isDownloadsFolder(folder: String): Boolean =
        folder.replace('\\', '/').trim('/').substringBefore('/') in listOf("Download", "Downloads")

    private fun stripMediaRoot(folder: String): String {
        val parts = folder.replace('\\', '/').split('/').filter { it.isNotBlank() && it != "." && it != ".." }
        return (if (parts.firstOrNull() in listOf("Pictures", "Movies", "Download", "Downloads")) parts.drop(1) else parts).joinToString("/")
    }

    private fun mimeForName(name: String): String? = when (name.substringAfterLast('.', "").lowercase()) {
        "jpg", "jpeg" -> "image/jpeg"
        "png" -> "image/png"
        "gif" -> "image/gif"
        "webp" -> "image/webp"
        "avif" -> "image/avif"
        "mp4", "m4v" -> "video/mp4"
        "webm" -> "video/webm"
        "mov" -> "video/quicktime"
        "mkv" -> "video/x-matroska"
        "avi" -> "video/x-msvideo"
        else -> null
    }

    @Suppress("DEPRECATION")
    private fun isWifiConnection(): Boolean {
        val manager = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager
        // Unlike active-network capabilities, this API reports a VPN's underlying
        // default network. Unknown transport stays blocked by the Wi-Fi policy.
        val info = manager.activeNetworkInfo ?: return false
        return info.isConnected && info.type == ConnectivityManager.TYPE_WIFI
    }

    private fun availableSpace(): Long = StatFs(getExternalFilesDir(null)?.absolutePath ?: filesDir.absolutePath).availableBytes

    private fun copyChunks(file: File, output: java.io.OutputStream) { FileInputStream(file).use { copyChunks(it, output) } }
    private fun copyChunks(input: FileInputStream, output: java.io.OutputStream) {
        val buffer = ByteArray(64 * 1024)
        while (true) { val count = input.read(buffer); if (count < 0) break; output.write(buffer, 0, count) }
        output.flush()
    }
}

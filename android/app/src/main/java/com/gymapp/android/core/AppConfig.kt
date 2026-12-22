package com.gymapp.android.core

import com.gymapp.android.BuildConfig
import java.net.URI

object AppConfig {
    /** Empty until a real backend origin is configured for this build. */
    val apiBaseUrl: String = BuildConfig.FORMA_API_URL.trimEnd('/')

    private val rawApiUrl: String = BuildConfig.FORMA_API_URL.trim()

    /**
     * A release-blocking configuration problem. When set, the backend URL is
     * treated as absent so a misconfigured build never sends credentials to a
     * development server. Null in debug builds.
     */
    val configurationIssue: String? =
        if (BuildConfig.DEBUG) null else issueFor(rawApiUrl)

    val isBackendConfigured: Boolean
        get() = configurationIssue == null && (
            apiBaseUrl.startsWith("https://") ||
                (BuildConfig.DEBUG && apiBaseUrl.startsWith("http://"))
            )

    val buildChannel: String = BuildConfig.BUILD_CHANNEL

    /** Mirrors the iOS release check: HTTPS, public host, not the dev port. */
    fun issueFor(raw: String): String? {
        val value = raw.trim()
        if (value.isEmpty()) return null
        val uri = runCatching { URI(value) }.getOrNull()
        val host = uri?.host?.lowercase()
        if (uri == null || uri.scheme?.lowercase() != "https" || host.isNullOrEmpty() || isDevelopmentHost(host) || uri.port == 8787) {
            return "This release build points at $value, which is not a production HTTPS endpoint. Set FORMA_API_URL to the deployed API origin (https://...)."
        }
        return null
    }

    /** Loopback, private LAN, link-local and mDNS hosts are development addresses. */
    fun isDevelopmentHost(host: String): Boolean {
        val value = host.lowercase()
        if (value == "localhost" || value == "::1" || value == "[::1]" || value.endsWith(".local")) return true
        if (value.startsWith("127.") || value.startsWith("10.") ||
            value.startsWith("192.168.") || value.startsWith("169.254.")
        ) {
            return true
        }
        if (value.startsWith("172.")) {
            val second = value.split(".").getOrNull(1)?.toIntOrNull()
            if (second != null && second in 16..31) return true
        }
        return false
    }
}

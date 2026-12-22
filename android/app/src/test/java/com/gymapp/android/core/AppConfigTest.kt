package com.gymapp.android.core

import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class AppConfigTest {
    @Test
    fun acceptsAPublicHttpsOrigin() {
        assertNull(AppConfig.issueFor("https://forma-api.onrender.com"))
        assertNull(AppConfig.issueFor("https://api.forma.example"))
        assertNull(AppConfig.issueFor(""))
    }

    @Test
    fun rejectsDevelopmentAndPlainHttpOrigins() {
        assertNotNull(AppConfig.issueFor("http://api.forma.example"))
        assertNotNull(AppConfig.issueFor("https://localhost:8787"))
        assertNotNull(AppConfig.issueFor("https://127.0.0.1"))
        assertNotNull(AppConfig.issueFor("https://10.0.2.2:8787"))
        assertNotNull(AppConfig.issueFor("https://192.168.1.20:8787"))
        assertNotNull(AppConfig.issueFor("https://172.16.0.5"))
        assertNotNull(AppConfig.issueFor("https://forma.local"))
        assertNotNull(AppConfig.issueFor("https://api.forma.example:8787"))
        assertNotNull(AppConfig.issueFor("not a url"))
    }
}

import java.net.URI
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("com.google.devtools.ksp")
}

val configuredApiUrl: String = (findProperty("forma.apiUrl") as String?)
    ?: System.getenv("FORMA_API_URL")
    ?: ""
val debugApiUrl = configuredApiUrl.ifBlank { "http://10.0.2.2:8787" }

// Release signing credentials come from the environment or the machine-local
// Gradle properties file, never from the repository. Without them the release
// build stays unsigned (still useful for compile/R8 checks).
val releaseKeystorePath: String = (findProperty("forma.release.keystore") as String?)
    ?: System.getenv("FORMA_RELEASE_KEYSTORE")
    ?: ""
val releaseKeystorePassword: String = (findProperty("forma.release.keystorePassword") as String?)
    ?: System.getenv("FORMA_RELEASE_KEYSTORE_PASSWORD")
    ?: ""
val releaseKeyAlias: String = (findProperty("forma.release.keyAlias") as String?)
    ?: System.getenv("FORMA_RELEASE_KEY_ALIAS")
    ?: ""
val releaseKeyPassword: String = (findProperty("forma.release.keyPassword") as String?)
    ?: System.getenv("FORMA_RELEASE_KEY_PASSWORD")
    ?: ""
val releaseSigningRequested = listOf(
    releaseKeystorePath,
    releaseKeystorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).any { it.isNotBlank() }
val releaseSigningReady = releaseKeystorePath.isNotBlank() &&
    releaseKeystorePassword.isNotBlank() &&
    releaseKeyAlias.isNotBlank() &&
    releaseKeyPassword.isNotBlank() &&
    file(releaseKeystorePath).exists()
if (releaseSigningRequested && !releaseSigningReady) {
    throw GradleException(
        "Android release signing is only partly configured. Set FORMA_RELEASE_KEYSTORE, " +
            "FORMA_RELEASE_KEYSTORE_PASSWORD, FORMA_RELEASE_KEY_ALIAS and FORMA_RELEASE_KEY_PASSWORD " +
            "(or the matching forma.release.* Gradle properties), and make sure the keystore file exists.",
    )
}

// Release builds must never ship pointed at a development origin.
if (gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) } && configuredApiUrl.isNotBlank()) {
    val uri = runCatching { URI(configuredApiUrl.trim()) }.getOrNull()
    val host = uri?.host?.lowercase().orEmpty()
    val privateHost = host == "localhost" || host == "::1" || host.endsWith(".local") ||
        host.startsWith("127.") || host.startsWith("10.") || host.startsWith("192.168.") ||
        host.startsWith("169.254.") || host.startsWith("172.16.") || host.startsWith("172.17.") ||
        host.startsWith("172.18.") || host.startsWith("172.19.") || host.startsWith("172.2") ||
        host.startsWith("172.30.") || host.startsWith("172.31.")
    if (uri == null || uri.scheme?.lowercase() != "https" || privateHost || uri.port == 8787) {
        throw GradleException(
            "FORMA_API_URL must be a public https:// origin for release builds. Got: $configuredApiUrl",
        )
    }
}

android {
    namespace = "com.gymapp.android"
    compileSdk = 36
    buildToolsVersion = "36.0.0"

    defaultConfig {
        applicationId = "com.gymapp.android"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        vectorDrawables { useSupportLibrary = true }
    }

    signingConfigs {
        if (releaseSigningReady) {
            create("release") {
                storeFile = file(releaseKeystorePath)
                storePassword = releaseKeystorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            buildConfigField("String", "FORMA_API_URL", "\"$debugApiUrl\"")
            buildConfigField("String", "BUILD_CHANNEL", "\"debug\"")
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            buildConfigField("String", "FORMA_API_URL", "\"$configuredApiUrl\"")
            buildConfigField("String", "BUILD_CHANNEL", "\"production\"")
            if (releaseSigningReady) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    packaging {
        resources.excludes += setOf("/META-INF/{AL2.0,LGPL2.1}", "/META-INF/DEPENDENCIES")
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
        unitTests.isIncludeAndroidResources = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.12.01")
    implementation(composeBom)

    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.9.4")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.4")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.4")
    implementation("androidx.activity:activity-compose:1.12.4")

    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")

    implementation("androidx.navigation:navigation-compose:2.9.8")

    implementation("androidx.room:room-runtime:2.8.5")
    implementation("androidx.room:room-ktx:2.8.5")
    ksp("androidx.room:room-compiler:2.8.5")

    implementation("androidx.datastore:datastore-preferences:1.3.0")
    implementation("androidx.work:work-runtime-ktx:2.12.0")

    implementation("com.squareup.retrofit2:retrofit:3.0.0")
    implementation("com.squareup.retrofit2:converter-kotlinx-serialization:3.0.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("io.socket:socket.io-client:2.1.1") {
        exclude(group = "org.json", module = "json")
    }
    debugImplementation("com.squareup.okhttp3:logging-interceptor:4.12.0")

    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlin:kotlin-test:2.2.21")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.10.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation("androidx.test:core-ktx:1.7.0")

    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test.espresso:espresso-core:3.7.0")
    androidTestImplementation(composeBom)
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")

    debugImplementation("androidx.compose.ui:ui-tooling")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}

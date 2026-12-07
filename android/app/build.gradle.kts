import java.net.URI
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}

// Store candidates must never silently use a developer/debug certificate.
val releaseRequested = gradle.startParameter.taskNames.any {
    it.contains("release", ignoreCase = true) ||
        it.substringAfterLast(':') in setOf("build", "assemble", "bundle")
}
// Flutter passes --dart-define values as comma-separated Base64 entries.
val inviteTestDefine = Base64.getEncoder()
    .encodeToString("HIP_INVITE_TEST_BUILD=true".toByteArray(Charsets.UTF_8))
val flutterDartDefines = providers.gradleProperty("dart-defines")
    .getOrElse("")
    .split(',')
val inviteTestRequested = inviteTestDefine in flutterDartDefines
val profileRequested = gradle.startParameter.taskNames.any {
    it.contains("profile", ignoreCase = true)
}
check(!inviteTestRequested || (!releaseRequested && !profileRequested)) {
    "Use --debug for the HipLab invitation test APK."
}
check(!releaseRequested || keystorePropertiesFile.exists()) {
    "Release signing requires android/key.properties and the HipLab upload key."
}
if (inviteTestRequested) {
    val defines = flutterDartDefines.map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
        .associate { it.substringBefore('=') to it.substringAfter('=', "") }
    check(defines["HIP_RC_ANDROID_KEY"]?.startsWith("test_") == true) {
        "The HipLab invitation test APK requires a RevenueCat Test Store SDK key."
    }

    fun gateway(value: String?) = value?.let { runCatching { URI(it) }.getOrNull() }
        ?.takeIf { it.scheme.equals("https", ignoreCase = true) && it.host != null && it.userInfo == null }

    val aiGateway = gateway(defines["HIP_AI_GATEWAY_URL"])
    val inviteGateway = gateway(defines["HIP_INVITE_GATEWAY_URL"] ?: defines["HIP_AI_GATEWAY_URL"])
    check(aiGateway != null && inviteGateway != null &&
        aiGateway.host.equals(inviteGateway.host, ignoreCase = true) &&
        aiGateway.port == inviteGateway.port) {
        "Configure the HipLab invitation test APK with AI and invite URLs on the same HTTPS test Worker."
    }
}

android {
    namespace = "com.ugk.hiplab"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.ugk.hiplab"
        manifestPlaceholders["hipLabAppLabel"] = "@string/app_name"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (keystorePropertiesFile.exists()) {
        signingConfigs {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile") as String)
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        if (inviteTestRequested) {
            getByName("debug") {
                applicationIdSuffix = ".invitetest"
                manifestPlaceholders["hipLabAppLabel"] = "HipLab Invite Test"
            }
        }
        release {
            // Missing credentials leave no signing config; never fall back to debug.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                null
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

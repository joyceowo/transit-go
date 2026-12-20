import java.util.Properties
import java.util.Base64
import java.net.URI

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Keep emulator upgrades on the existing development certificate. Store signing
// is explicit and must never fall back to the debug keystore.
val storeBuild = providers.gradleProperty("transitStore").orNull == "true"

val defines = providers.gradleProperty("dart-defines").orNull.orEmpty()
            .split(",").filter { it.isNotBlank() }
            .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
val transitLive = defines.filter { it.startsWith("DATA_MODE=") } == listOf("DATA_MODE=live")

android {
    buildFeatures { buildConfig = true }
    if (storeBuild) {
        require(transitLive) { "Store build requires --dart-define=DATA_MODE=live" }
        val api = defines.lastOrNull { it.startsWith("API_BASE=") }?.substringAfter("=")
        val uri = api?.let { URI(it) }
        require(uri?.scheme == "https" && !uri.host.isNullOrBlank() && uri.userInfo == null) {
            "Store signing requires --dart-define=API_BASE=https://..."
        }
        val keys = Properties()
        val keyFile = rootProject.file("key.properties")
        require(keyFile.isFile) { "Missing android/key.properties for store signing" }
        keyFile.inputStream().use { keys.load(it) }
        fun requiredKey(name: String) = keys.getProperty(name)?.takeIf { it.isNotBlank() }
            ?: error("Missing $name in android/key.properties")
        signingConfigs.create("upload") {
            storeFile = rootProject.file(requiredKey("storeFile"))
            storePassword = requiredKey("storePassword")
            keyAlias = requiredKey("keyAlias")
            keyPassword = requiredKey("keyPassword")
        }
    }
    namespace = "tw.greenway.greenway"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // Keep DEX page-aligned and directly mappable on first launch.
    packaging.dex.useLegacyPackaging = false

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "tw.greenway.greenway"
        buildConfigField("boolean", "TRANSIT_LIVE", transitLive.toString())

        manifestPlaceholders["transitApp"] = ".TransitApplication"
        manifestPlaceholders["transitLabel"] = "搭搭虎"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // A dedicated x64 emulator APK can use Skia without changing ARM or
    // universal builds. Keep the normal release network policy on both.
    if (project.findProperty("target-platform") == "android-x64") {
        sourceSets.getByName("release").manifest.srcFile("src/x64/AndroidManifest.xml")
    }

    val replayProbe = project.findProperty("target").toString().endsWith("replay_guard.dart")
    if (replayProbe) {
        require(!storeBuild && defines.filter { it.startsWith("DATA_MODE=") } == listOf("DATA_MODE=replay"))
        sourceSets.getByName("debug").manifest.srcFile("src/replayGuard/AndroidManifest.xml")
    }

    buildTypes {
        configureEach {
            if (!storeBuild || name != "release") {
                applicationIdSuffix = if (transitLive || "DATA_MODE=cacheOnly" in defines) ".devlive" else ".dev"
            }
        }
        debug {
            if (replayProbe) {
                applicationIdSuffix = ".replayguard"
                manifestPlaceholders["transitApp"] = ".ReplayGuardApplication"
                manifestPlaceholders["transitLabel"] = "Replay Guard"
            }
            if (project.findProperty("target").toString().endsWith("widget_probe.dart")) {
                applicationIdSuffix = ".widgetprobe"
                manifestPlaceholders["transitApp"] = ".WidgetProbeApplication"
                manifestPlaceholders["transitLabel"] = "站牌驗證"
            }
            if (project.findProperty("target").toString().endsWith("offline_probe.dart")) {
                applicationIdSuffix = ".offlineprobe"
                manifestPlaceholders["transitLabel"] = "離線更新觀測"
            }
            if (project.findProperty("target").toString().endsWith("transfer_probe.dart")) {
                applicationIdSuffix = ".transferprobe"
                manifestPlaceholders["transitApp"] = ".ProbeApplication"
            }
        }
        release {
            // A clean-install benchmark must never replace the normal app or its data.
            if (project.findProperty("target").toString().endsWith("startup_probe.dart")) {
                applicationIdSuffix = ".startupprobe"
            }
            signingConfig = signingConfigs.getByName(if (storeBuild) "upload" else "debug")
        }
    }
}

flutter {
    source = "../.."
}

import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Platformy `flutter build --target-platform` i ich katalogi `lib/` w APK.
val flutterAbis = mapOf(
    "android-arm" to "armeabi-v7a",
    "android-arm64" to "arm64-v8a",
    "android-x64" to "x86_64",
)

// Podpis wydań: android/key.properties (poza gitem) z storeFile, storePassword, keyAlias
// i keyPassword. Bez tego pliku wydanie dostaje klucz debug, tylko do prób u siebie.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "io.github.gudaja.flutchat"
    // flutter_local_notifications 23 i androidx.core 1.19 wymagają SDK 37.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Wymagane przez flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "io.github.gudaja.flutchat"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Wtyczka Fluttera ustawia filtr trzech ABI także przy `--target-platform`, a Darta
        // i silnik buduje tylko dla wybranych. Biblioteki wtyczek (libmpv) w pozostałych
        // katalogach `lib/` to martwy balast, a urządzenie, które wybierze taki katalog
        // (32-bitowy ARM, x86_64), nie znajdzie `libflutter.so` i zamknie się przy starcie.
        val targetPlatform = project.findProperty("target-platform") as String?
        if (targetPlatform != null) {
            ndk {
                abiFilters.clear()
                abiFilters += targetPlatform.split(",").map { flutterAbis.getValue(it) }
            }
        }
    }

    signingConfigs {
        if (keyProperties.isNotEmpty()) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Motywy Theme.AppCompat (res/values*/styles.xml): okno odcisku palca z local_auth na
    // Androidzie 8 i starszych wymaga ich, inaczej aplikacja się zamyka. Ta sama wersja
    // biblioteki trafia już do aplikacji przez open_filex.
    implementation("androidx.appcompat:appcompat:1.6.1")
}

import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing credentials loaded from gitignored android/key.properties.
// Never commit real keystores or signing passwords into source control.
// Production release builds fail explicitly if signing is missing or invalid.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val requiredSigningKeys = listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
val isReleaseBuildRequested = gradle.startParameter.taskNames.any { task ->
    task.contains("Release", ignoreCase = true)
}

fun missingReleaseSigningReason(): String? {
    if (!keystorePropertiesFile.exists()) {
        return "Missing android/key.properties. Copy android/key.properties.example " +
            "to android/key.properties and configure a production keystore."
    }
    val missing = requiredSigningKeys.filter { key ->
        keystoreProperties.getProperty(key).isNullOrBlank()
    }
    if (missing.isNotEmpty()) {
        return "android/key.properties is missing required key(s): ${missing.joinToString(", ")}."
    }
    val storePath = keystoreProperties.getProperty("storeFile")!!
    val storeFile = file(storePath)
    if (!storeFile.exists()) {
        return "Release keystore file not found at '$storePath' (configured in android/key.properties)."
    }
    return null
}

if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val releaseSigningError = missingReleaseSigningReason()
val hasValidReleaseKeystore = releaseSigningError == null

if (isReleaseBuildRequested && !hasValidReleaseKeystore) {
    throw GradleException(
        "DayForge release build blocked: $releaseSigningError " +
            "Refusing to fall back to debug signing."
    )
}

android {
    namespace = "com.dayforge.dayforge"
    // flutter_local_notifications 23.x requires compileSdk >= 37 and core library desugaring.
    compileSdk = maxOf(37, flutter.compileSdkVersion)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.dayforge.dayforge"
        // local_auth 3.x, flutter_local_notifications 23.x, and
        // flutter_secure_storage 11.x require minSdk >= 24.
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        multiDexEnabled = true
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasValidReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Never fall back to debug signing for release builds.
            if (hasValidReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
            // Keep R8 minification disabled until SQLCipher/Tink/Gson keep rules
            // are verified on an Android device build.
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

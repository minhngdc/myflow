import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Explicit QA builds install beside the user's app, with separate SQLite/Keystore.
val myflowQaBuild = providers.environmentVariable("MYFLOW_QA_BUILD").orNull == "1"
val myflowDeviceQaRun = (project.findProperty("dart-defines") as? String)
    ?.split(",")?.any { encoded ->
        runCatching { String(Base64.getDecoder().decode(encoded)).let { it.startsWith("QA_ROLE=") || it == "MYFLOW_QA_ONLY=true" } }.getOrDefault(false)
    } ?: false
check(!myflowDeviceQaRun || myflowQaBuild) { "Device QA must set MYFLOW_QA_BUILD=1 to protect the installed MyFlow app." }

android {
    namespace = "vn.myflow.myflow"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = if (myflowQaBuild) "vn.myflow.myflow.qa" else "vn.myflow.myflow"
        manifestPlaceholders["myflowAllowCleartext"] = if (myflowQaBuild) "true" else "false"
        manifestPlaceholders["myflowAppLabel"] = if (myflowQaBuild) "MyFlow QA" else "MyFlow"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Credentials come only from the process environment; never write them to source/logs.
    val releaseStore = providers.environmentVariable("MYFLOW_KEYSTORE_PATH").orNull
    val releaseAlias = providers.environmentVariable("MYFLOW_KEY_ALIAS").orNull
    val releaseStorePassword = providers.environmentVariable("MYFLOW_STORE_PASSWORD").orNull
    val releaseKeyPassword = providers.environmentVariable("MYFLOW_KEY_PASSWORD").orNull
    val hasReleaseSigning = listOf(releaseStore, releaseAlias, releaseStorePassword, releaseKeyPassword).all { !it.isNullOrBlank() }
    if (hasReleaseSigning) {
        signingConfigs.create("release") {
            storeFile = file(releaseStore!!)
            keyAlias = releaseAlias
            storePassword = releaseStorePassword
            keyPassword = releaseKeyPassword
        }
    }
    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            // Missing release credentials produces an UNSIGNED candidate, never a debug-signed production APK.
            signingConfig = if (hasReleaseSigning) signingConfigs.getByName("release")
                else if (myflowQaBuild && providers.environmentVariable("MYFLOW_INTERNAL_SIGNING").orNull == "1") signingConfigs.getByName("debug")
                else null
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

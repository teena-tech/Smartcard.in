import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "in.thesmartcards.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "in.thesmartcards.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        val keystorePropertiesFile = rootProject.file("key.properties")
        val keystoreProperties = Properties()
        if (keystorePropertiesFile.exists()) {
            keystoreProperties.load(FileInputStream(keystorePropertiesFile))
            val storePath = keystoreProperties["storeFile"] as String?
            val keyStoreFile = storePath?.let { rootProject.file(it) }
            if (keyStoreFile != null && keyStoreFile.exists()) {
                create("release") {
                    keyAlias = keystoreProperties["keyAlias"] as String
                    keyPassword = keystoreProperties["keyPassword"] as String
                    storeFile = keyStoreFile
                    storePassword = keystoreProperties["storePassword"] as String
                }
            }
        }
    }

    buildTypes {
        val stripNativeSymbols = (project.findProperty("strip-native-symbols") as? String)
            ?.toBooleanStrictOrNull() == true

        release {
            signingConfig = signingConfigs.findByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            ndk {
                debugSymbolLevel = if (stripNativeSymbols) "NONE" else "SYMBOL_TABLE"
            }
        }
    }

    gradle.taskGraph.whenReady {
        val isReleaseTask = allTasks.any {
            it.name.contains("Release", ignoreCase = true)
        }
        if (isReleaseTask && signingConfigs.findByName("release") == null) {
            throw GradleException(
                "Missing valid android/key.properties or keystore file for release build. " +
                    "Refusing to sign a release build with the debug key."
            )
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    packaging {
        val rawTargets = (project.findProperty("target-platforms")
            ?: project.findProperty("target-platform"))?.toString().orEmpty()
        val targetPlatforms = rawTargets.split(",").map { it.trim() }.filter { it.isNotEmpty() }
        val arm64OnlyBuild = targetPlatforms.contains("android-arm64") &&
            !targetPlatforms.contains("android-arm")

        jniLibs {
            useLegacyPackaging = true
            excludes += listOf(
                "lib/x86/**",
                "lib/x86_64/**",
                "**/libsqlite3.so"
            )
            if (arm64OnlyBuild) {
                excludes += "lib/armeabi-v7a/**"
            }
        }
        resources {
            excludes += listOf(
                "META-INF/*.kotlin_module",
                "META-INF/*.version",
                "META-INF/LICENSE*",
                "META-INF/NOTICE*",
                "META-INF/*.txt",
                "META-INF/DEPENDENCIES",
                "META-INF/com/**",
                "google/**/*.proto",
                "DebugProbesKt.bin"
            )
        }
    }
}

flutter {
    source = "../.."
}


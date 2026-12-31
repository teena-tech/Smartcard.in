import org.jetbrains.kotlin.gradle.dsl.JvmTarget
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
    namespace = "com.antz_media_solutions.SmartCards"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.antz_media_solutions.SmartCards"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true

        val localProps = Properties()
        val localPropsFile = rootProject.file("local.properties")
        if (localPropsFile.exists()) {
            FileInputStream(localPropsFile).use { localProps.load(it) }
        }
        var envMapsKey: String? = null
        val envFile = rootProject.file("../.env")
        if (envFile.exists()) {
            envFile.readLines().forEach { rawLine ->
                val line = rawLine.trim()
                if (line.startsWith("GOOGLE_MAPS_API_KEY=")) {
                    envMapsKey = line.substringAfter("GOOGLE_MAPS_API_KEY=")
                        .trim()
                        .removeSurrounding("\"")
                        .removeSurrounding("'")
                }
            }
        }
        val mapsApiKey = (project.findProperty("GOOGLE_MAPS_API_KEY") as? String)?.takeIf { it.isNotBlank() }
            ?: System.getenv("GOOGLE_MAPS_API_KEY")?.takeIf { it.isNotBlank() }
            ?: localProps.getProperty("GOOGLE_MAPS_API_KEY")?.takeIf { it.isNotBlank() }
            ?: envMapsKey?.takeIf { it.isNotBlank() }
            ?: "YOUR_RESTRICTED_API_KEY"
        manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey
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
                    enableV1Signing = true
                    enableV2Signing = true
                }
            }
        }
    }

    buildTypes {
        val stripNativeSymbols = (project.findProperty("strip-native-symbols") as? String)
            ?.toBooleanStrictOrNull() == true

        getByName("debug") {
            signingConfigs.findByName("release")?.let {
                signingConfig = it
            }
        }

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

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}


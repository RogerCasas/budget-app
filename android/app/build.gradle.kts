import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing. The signing key must NEVER be committed to git.
// It is read from environment variables (set by GitHub Actions secrets) or,
// on a developer machine, from android/key.properties (git-ignored).
// See docs/RELEASING.md.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun signingValue(env: String, prop: String): String? =
    System.getenv(env) ?: keyProps.getProperty(prop)

val releaseStoreFile = signingValue("BUDGET_KEYSTORE_PATH", "storeFile")

android {
    namespace = "io.github.rogercasas.budget_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.rogercasas.budget_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 9+. The fingerprint dialog library can crash on Android 8
        // and older, and those versions stopped getting security updates
        // years ago. See docs/LEARNING.md (step 5).
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Android lint's "vital" check crashes inside the image_picker plugin
    // with a NoSuchMethodError in lint's own Java parser (a bug in the lint
    // tool, not in our code or the plugin's). Turning off this check for
    // release builds is the standard workaround. Our own code is still
    // checked by `flutter analyze` in CI. Re-enable when lint is fixed.
    lint {
        checkReleaseBuilds = false
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = signingValue("BUDGET_KEYSTORE_PASSWORD", "storePassword")
                keyAlias = signingValue("BUDGET_KEY_ALIAS", "keyAlias")
                keyPassword = signingValue("BUDGET_KEY_PASSWORD", "keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Extra shrinker rules (see the file for why).
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // Without a release key we fall back to the debug key so local
            // test builds still work. Such APKs are for testing only: each
            // machine has a different debug key, so they cannot update each
            // other.
            signingConfig = if (releaseStoreFile != null) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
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

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// The upload key, when the build has one: from the environment on GitHub (secrets), or a
// keystore.properties file next to this one on a computer. Without it the release is unsigned.
val uploadStore: String? = System.getenv("UPLOAD_KEYSTORE_PATH")
val uploadStorePassword: String? = System.getenv("UPLOAD_KEYSTORE_PASSWORD")
val uploadKeyAlias: String? = System.getenv("UPLOAD_KEY_ALIAS")
val uploadKeyPassword: String? = System.getenv("UPLOAD_KEY_PASSWORD")

// App check (coach/src/guard.js). The Google Cloud project number Play Integrity is linked to:
// not a secret, from the environment on GitHub or -PplayCloudProject on a computer; 0 leaves the
// check off in the app. The debug token lets test builds through instead: only ever given as
// -PappCheckDebugToken for a build that stays on a test phone, never written in this repository
// and never in a release build.
val playCloudProject: Long = ((findProperty("playCloudProject") as String?) ?: System.getenv("PLAY_CLOUD_PROJECT_NUMBER"))?.trim()?.toLongOrNull() ?: 0L
val appCheckDebugToken: String = ((findProperty("appCheckDebugToken") as String?) ?: "").filter { it.isLetterOrDigit() || it in "-_." }

android {
    namespace = "com.chessgamekiller.app"
    compileSdk = 36

    defaultConfig {
        // The same name as the iPhone app's bundle ID, so both stores carry one name.
        applicationId = "com.chessgamekiller.app"
        minSdk = 26
        targetSdk = 36
        // Each GitHub build gets a higher number, which Google Play needs for every upload.
        versionCode = (System.getenv("GITHUB_RUN_NUMBER")?.toIntOrNull() ?: 1)
        versionName = "1.0.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("long", "PLAY_CLOUD_PROJECT", "${playCloudProject}L")
        buildConfigField("String", "APP_CHECK_DEBUG_TOKEN", "\"\"")
    }

    signingConfigs {
        if (uploadStore != null && File(uploadStore).exists()) {
            create("upload") {
                storeFile = File(uploadStore)
                storePassword = uploadStorePassword
                keyAlias = uploadKeyAlias
                keyPassword = uploadKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            buildConfigField("String", "APP_CHECK_DEBUG_TOKEN", "\"$appCheckDebugToken\"")
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfigs.findByName("upload")?.let { signingConfig = it }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures { compose = true; buildConfig = true }

    // Stockfish ships as a program named libstockfish.so, so Android unpacks it where programs may run.
    packaging { jniLibs { useLegacyPackaging = true } }
}

kotlin { jvmToolchain(17) }

dependencies {
    implementation(project(":chess"))

    val composeBom = platform("androidx.compose:compose-bom:2025.06.01")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.core:core-ktx:1.16.0")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.1")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("androidx.exifinterface:exifinterface:1.4.1")
    // The iPhone's films: the lava opening, the rivals' welcomes, the intro and the rooms.
    implementation("androidx.media3:media3-exoplayer:1.6.1")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("com.google.firebase:firebase-messaging:24.1.1")
    // Google Play Billing, for Premium.
    implementation("com.android.billingclient:billing:8.0.0")
    // Play Integrity: Google Play vouches to the coach and the scanner that this is the real app.
    implementation("com.google.android.play:integrity:1.4.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
    androidTestImplementation(composeBom)
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
    debugImplementation("androidx.compose.ui:ui-tooling")
}

plugins {
    alias(libs.plugins.androidApplication)
    alias(libs.plugins.kotlinAndroid)
    alias(libs.plugins.composeCompiler)
    alias(libs.plugins.kotlinSerialization)
}

android {
    namespace = "com.aymen.dexbridge.android"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.aymen.galaxdeck.companion"
        minSdk = 29
        targetSdk = 36
        versionCode = 5
        versionName = "1.1.0"
    }

    signingConfigs {
        val storePath = providers.gradleProperty("DEXBRIDGE_STORE_FILE").orNull
            ?: System.getenv("DEXBRIDGE_STORE_FILE")
            ?: "../keystore/galaxdeck-release.jks"
        val storePass = providers.gradleProperty("DEXBRIDGE_STORE_PASSWORD").orNull
            ?: System.getenv("DEXBRIDGE_STORE_PASSWORD")
        val alias = providers.gradleProperty("DEXBRIDGE_KEY_ALIAS").orNull
            ?: System.getenv("DEXBRIDGE_KEY_ALIAS")
            ?: "galaxdeck"
        val keyPass = providers.gradleProperty("DEXBRIDGE_KEY_PASSWORD").orNull
            ?: System.getenv("DEXBRIDGE_KEY_PASSWORD")
            ?: storePass

        if (!storePass.isNullOrBlank() && !keyPass.isNullOrBlank() && file(storePath).exists()) {
            create("release") {
                storeFile = file(storePath)
                storePassword = storePass
                keyAlias = alias
                keyPassword = keyPass
            }
        }
    }

    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.findByName("release")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    implementation(project(":shared"))
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.kotlinx.coroutines.android)

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons)
    implementation(libs.play.services.code.scanner)
    implementation(libs.androidx.biometric)
    implementation(libs.androidx.fragment.ktx)
    implementation(libs.kotlinx.serialization.json)
}

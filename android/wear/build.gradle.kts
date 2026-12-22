plugins {
    id("com.android.application")
}

android {
    namespace = "com.tripletwenty.sight.wear"
    compileSdk = 36

    defaultConfig {
        // Same as the phone app: Wear OS only links apps that share an ID and signing key.
        applicationId = "com.tripletwenty.sight"
        minSdk = 30
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }

    // Release signing: the key and its password live outside the repo, in ~/.gradle/gradle.properties
    // (sightKeystore, sightKeystorePassword, sightKeyAlias). Without them, release builds are unsigned.
    val keystore = providers.gradleProperty("sightKeystore").orNull
    signingConfigs {
        if (keystore != null) create("release") {
            storeFile = file(keystore)
            storePassword = providers.gradleProperty("sightKeystorePassword").get()
            keyAlias = providers.gradleProperty("sightKeyAlias").orNull ?: "sight"
            keyPassword = storePassword
        }
    }

    buildTypes {
        release {
            if (keystore != null) signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-wearable:20.0.1")
}

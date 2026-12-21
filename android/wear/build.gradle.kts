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

    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-wearable:20.0.1")
}

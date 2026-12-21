plugins {
    id("com.android.application")
}

android {
    namespace = "com.tripletwenty.sight"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.tripletwenty.sight"
        minSdk = 26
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
    testImplementation("junit:junit:4.13.2")
}

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "cyrustourist.ir.app"

    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    // فشرده‌سازی کتابخانه‌های بومی (.so) داخل APK برای کم شدن حجم دانلود
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    defaultConfig {
        applicationId = "cyrustourist.ir.app"

        minSdk = maxOf(flutter.minSdkVersion, 23)
        // مایکت: targetSdk باید حداقل 34 باشد (مهلت: 1 آبان 1405)
        targetSdk = maxOf(flutter.targetSdkVersion, 34)

        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // معماری‌ها از --target-platform می‌آید (workflow دو بار می‌سازد:
        // android-arm64 برای مایکت، android-arm برای سایت). هر APK فقط ABI خودش را
        // داشته باشد تا گوشی ۶۴ بیتی، APK ۳۲ بیتی را اشتباهی ۶۴ بیتی اجرا نکند.
        val targetPlatforms = (project.findProperty("target-platform") as String?)
            ?: "android-arm,android-arm64"
        ndk {
            abiFilters.clear()
            targetPlatforms.split(",").map { it.trim() }.forEach { platform ->
                when (platform) {
                    "android-arm" -> abiFilters += "armeabi-v7a"
                    "android-arm64" -> abiFilters += "arm64-v8a"
                }
            }
        }
    }

    signingConfigs {
        create("release") {
            val keystorePath = System.getenv("CYRUS_KEYSTORE_PATH")
            val storePasswordValue = System.getenv("CYRUS_STORE_PASSWORD")
            val keyPasswordValue = System.getenv("CYRUS_KEY_PASSWORD")
            val aliasValue = System.getenv("CYRUS_KEY_ALIAS")

            if (keystorePath.isNullOrBlank() ||
                storePasswordValue.isNullOrBlank() ||
                keyPasswordValue.isNullOrBlank() ||
                aliasValue.isNullOrBlank()
            ) {
                throw GradleException(
                    "Release signing secrets are missing."
                )
            }

            storeFile = file(keystorePath)
            storePassword = storePasswordValue
            keyAlias = aliasValue
            keyPassword = keyPasswordValue
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")

            isMinifyEnabled = true
            isShrinkResources = true

            proguardFiles(
                getDefaultProguardFile(
                    "proguard-android-optimize.txt"
                ),
                "proguard-rules.pro"
            )
        }

        debug {
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")

    // فشرده‌سازی ویدیوی استوری روی گوشی (HEVC)
    implementation("androidx.media3:media3-transformer:1.5.1")
    implementation("androidx.media3:media3-effect:1.5.1")
    implementation("androidx.media3:media3-common:1.5.1")
}

// جستجو با تصویر (ML Kit) یک نسخه‌ی قدیمی firebase-iid با خود می‌آورد که
// کلاس‌هایش با firebase-messaging جدید تکراری است (خطای
// checkReleaseDuplicateClasses). از نسخه‌ی ۲۳ به بعد این کلاس‌ها داخل
// firebase-messaging هستند، پس حذف کتابخانه‌ی قدیمی بی‌خطر است.
configurations.all {
    exclude(group = "com.google.firebase", module = "firebase-iid")
}

flutter {
    source = "../.."
}

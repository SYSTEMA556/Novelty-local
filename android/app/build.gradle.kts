import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localPropertiesFile.reader().use { reader ->
        localProperties.load(reader)
    }
}

val keystoreProperties = Properties()
val keystorePropertiesFile = file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}

android {
    namespace = "moe.l4ph.novelty"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "moe.l4ph.novelty"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // VOICEVOX コア（Android 版）の要件に合わせて下限を上げる
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // 64bit の ARM（arm64-v8a）だけにする。VOICEVOX・kanalizer も arm64 版しか
        // 入れていないうえ、今のスマホはどれも arm64 のため。ほかの CPU 向けの
        // 部品（32bit ARM・x86_64）が入らない分、APK が小さくなる
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    // 声のモデル（.vvm）と辞書（.zip）は圧縮せずに入れる
    // （元々圧縮済みで、圧縮しないとファイルの大きさをそのまま取れるため）
    androidResources {
        noCompress += listOf("vvm", "zip")
    }

    buildTypes {
        getByName("release") {
            // VOICEVOX コアを縮小（R8）で壊さないための指定
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation(platform("org.jetbrains.kotlin:kotlin-bom:1.8.0"))
    // VOICEVOX コア（CI が android/voicevox-maven に公式の配布物を展開する）
    implementation("jp.hiroshiba.voicevoxcore:voicevoxcore-android:0.17.1")
}

import com.android.build.api.artifact.SingleArtifact
import java.util.Properties
import java.util.zip.ZipFile

plugins {
    id("com.android.application")
}

// The app has nothing of the game in it: the game's code is translated on the device, from the
// player's disc.
//
// -PownGame: a build for yourself, with the game's code, recompiled from your own disc in the
// desktop checkout gwg.desktopDir (android/local.properties or -Pgwg.desktopDir=...; BUILDING.md),
// compiled into the app: modules/RGLE7D/<hash>/dolrecomp-output/generated.
val ownGame: Boolean = hasProperty("ownGame")
val localProperties = Properties().apply {
    val file = rootProject.file("local.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val desktopDir: String? = if (!ownGame) null else
    (findProperty("gwg.desktopDir") as String?) ?: localProperties.getProperty("gwg.desktopDir")

// The newest recompile there (make recompile keeps one folder per main.dol and recompiler).
val generatedDir: File? = desktopDir?.let { dir ->
    File(dir, "modules/RGLE7D").listFiles()
        ?.map { File(it, "dolrecomp-output/generated") }
        ?.filter { File(it, "generated.h").exists() }
        ?.maxByOrNull { File(it, "generated.h").lastModified() }
}

// Release signing: GitHub's release build sets GWG_KEYSTORE and the rest, a PC has
// android/keystore.properties (see keystore.properties.example). With neither, assembleRelease
// makes an unsigned APK.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("keystore.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
fun signing(variable: String, property: String): String? =
    System.getenv(variable)?.takeIf { it.isNotEmpty() } ?: keystoreProperties.getProperty(property)
val keystore: String? = signing("GWG_KEYSTORE", "storeFile")

// The port's version (VERSION, a.b.c). Android wants a number that goes up too.
val portVersion = rootProject.file("../VERSION").readText().trim()
val portVersionCode = portVersion.split(".").map { it.toInt() }.let { (a, b, c) -> a * 10000 + b * 100 + c }

val gwgAbi: String = (findProperty("gwgAbi") as String?) ?: "arm64-v8a"

val repoDir = rootProject.layout.projectDirectory.dir("..")

android {
    namespace = "io.github.wootbeer.gwgrecomp"
    compileSdk = 35
    ndkVersion = "28.2.13676358"

    defaultConfig {
        applicationId = "io.github.wootbeer.gwgrecomp"
        minSdk = 30
        targetSdk = 35
        versionCode = portVersionCode
        versionName = portVersion

        ndk {
            // -PgwgAbi=x86_64: for the Android emulator on a PC. (Phones are arm64.)
            abiFilters += gwgAbi
        }

        externalNativeBuild {
            cmake {
                arguments += listOf("-DANDROID_STL=c++_shared")
                // The online leaderboard server built in: -PleaderboardUrl=https://...
                ((project.findProperty("leaderboardUrl") as String?) ?: "https://gwg-leaderboard.wootbeer.workers.dev").let {
                    arguments += "-DMODERNGEKKO_LEADERBOARD_URL=$it"
                }
                // The netplay join-code server built in: -PmatchmakerUrl=https://...
                ((project.findProperty("matchmakerUrl") as String?) ?: "https://gwg-match.wootbeer.workers.dev").let {
                    arguments += "-DMODERNGEKKO_MATCHMAKER_URL=$it"
                }
                arguments += "-DMODERNGEKKO_APP_VERSION=$portVersion"
                arguments += "-DMODERNGEKKO_RELEASES_REPO=wootbeer/gwgrecomp"
                if (generatedDir != null) {
                    arguments += "-DGWG_GENERATED_DIR=${generatedDir.absolutePath.replace('\\', '/')}"
                }
                // libmain.so (the runner, Dolphin's core, SDL) and, in a build of one's own, the
                // game's module.
                // The hooks: libadrenotools loads them from the app's native libraries to
                // open a custom GPU driver (Advanced > GPU driver), as Dolphin's app does.
                targets += "moderngekko-run"
                if (generatedDir != null) targets += "gRGLE7D_recomp"
                if (gwgAbi == "arm64-v8a") {
                    targets += listOf(
                        "hook_impl", "main_hook", "file_redirect_hook", "gsl_alloc_hook",
                    )
                }
            }
        }
    }

    signingConfigs {
        if (keystore != null) {
            create("release") {
                storeFile = rootProject.file(keystore)
                storePassword = signing("GWG_KEYSTORE_PASSWORD", "storePassword")
                keyAlias = signing("GWG_KEY_ALIAS", "keyAlias")
                keyPassword = signing("GWG_KEY_PASSWORD", "keyPassword") ?: storePassword
            }
        }
    }

    buildTypes {
        debug {
            // Android Studio's Run builds debug. Unoptimised game code is far too slow to play,
            // so the native side is optimised and keeps its debug info.
            externalNativeBuild {
                cmake {
                    arguments += "-DCMAKE_BUILD_TYPE=RelWithDebInfo"
                }
            }
        }
        release {
            isMinifyEnabled = false
            if (keystore != null) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    // libadrenotools (Dolphin's custom GPU driver loading) needs the libraries unpacked.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    // SDL's own Java side (SDLActivity and the rest), from Dolphin's SDL, so it is always the
    // version the native side is built with.
    sourceSets {
        getByName("main") {
            java.directories.add("../../lib/ModernGekko/vendor/dolphin/Externals/SDL/SDL/android-project/app/src/main/java")
        }
    }

    externalNativeBuild {
        cmake {
            path = file("../CMakeLists.txt")
            version = "3.31.6"
        }
    }

    lint {
        abortOnError = false
    }
}

// Without the generated code the configure would fail deep in CMake; say so plainly instead.
tasks.matching { it.name.startsWith("configureCMake") }.configureEach {
    doFirst {
        if (ownGame && generatedDir == null) {
            throw GradleException(
                (if (desktopDir == null) "-PownGame needs gwg.desktopDir in android/local.properties"
                else "No recompiled game in $desktopDir/modules/RGLE7D: run make recompile " +
                    "(or tools\\build-windows.ps1 recompile) there first (BUILDING.md)") +
                ". The standard app needs neither: leave out -PownGame.")
        }
    }
}

// Assets the app copies into its storage at first start (SetupActivity): Dolphin's Sys data,
// and our default game settings and Hacks list (config/).
abstract class CollectAssets : DefaultTask() {
    @get:InputDirectory
    abstract val sysDir: DirectoryProperty

    @get:InputDirectory
    abstract val configDir: DirectoryProperty

    @get:InputFiles
    abstract val noticeFiles: ConfigurableFileCollection

    @get:InputDirectory
    abstract val dolphinLicenses: DirectoryProperty

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @TaskAction
    fun collect() {
        val out = outputDir.get().asFile
        out.deleteRecursively()
        val sys = out.resolve("Sys")
        sysDir.get().asFile.walkTopDown().forEach { file ->
            val relative = file.relativeTo(sysDir.get().asFile).invariantSeparatorsPath
            // Not used here: Dolphin's UI themes and the other languages' title lists.
            val skip = relative.startsWith("Themes") ||
                (relative.startsWith("wiitdb-") && relative != "wiitdb-en.txt")
            if (file.isFile && !skip) file.copyTo(sys.resolve(relative), overwrite = true)
        }
        val config = configDir.get().asFile
        // (Not ModuleProfiles: for the compiler, 7 MB.)
        config.walkTopDown().onEnter { it.name != "ModuleProfiles" }.filter { it.isFile }.forEach {
            it.copyTo(out.resolve("config").resolve(it.relativeTo(config)), overwrite = true)
        }
        val licenses = out.resolve("licenses")
        licenses.mkdirs()
        // Each named by its folder: gwgrecomp, ModernGekko, dolphin...
        noticeFiles.forEach { it.copyTo(licenses.resolve(it.parentFile.name + ".txt"), overwrite = true) }
        dolphinLicenses.get().asFile.copyRecursively(licenses.resolve("Dolphin"), overwrite = true)
    }
}

val collectAssets = tasks.register<CollectAssets>("collectAssets") {
    sysDir.set(repoDir.dir("lib/ModernGekko/vendor/dolphin/Data/Sys"))
    configDir.set(repoDir.dir("config"))
    val dolphin = "lib/ModernGekko/vendor/dolphin"
    noticeFiles.from(
        repoDir.file("COPYING"), repoDir.file("lib/ModernGekko/LICENSE"), repoDir.file("$dolphin/COPYING"),
        repoDir.file("$dolphin/Externals/SDL/SDL/LICENSE.txt"),
        repoDir.file("$dolphin/Externals/libadrenotools/LICENSE"))
    dolphinLicenses.set(repoDir.dir("$dolphin/LICENSES"))
    outputDir.set(layout.buildDirectory.dir("generated/gwgassets"))
}

// The APK has none of the disc's files, and the game's code only in a build of one's own (named
// "-own-game"). Fails the build if a file in it is named like a disc image or one of the game's files, or starts like a
// Wii disc image.
abstract class CheckApkHasNoGameFiles : DefaultTask() {
    @get:InputFiles
    abstract val apkDir: DirectoryProperty

    @get:Input
    abstract val withGame: Property<Boolean>

    @TaskAction
    fun check() {
        val extensions = listOf(
            ".iso", ".rvz", ".wbfs", ".wia", ".gcz", ".ciso", ".nkit", ".dol", ".rel",
            ".kraw", ".brsar", ".tpl", ".spt", ".spd")
        val found = mutableListOf<String>()
        apkDir.get().asFileTree.matching { include("**/*.apk") }.forEach { apk ->
            ZipFile(apk).use { zip ->
                for (entry in zip.entries()) {
                    if (entry.isDirectory) continue
                    val name = entry.name.lowercase()
                    val code = name.contains("rgle7d_recomp") && !withGame.get()
                    val named = extensions.any { name.endsWith(it) } || name.contains("/rgle7d/") || code
                    // A Wii disc has its magic word 0x5D1C9EA3 at 0x18.
                    val header = ByteArray(0x1C)
                    val read = zip.getInputStream(entry).use { it.readNBytes(header, 0, header.size) }
                    val wiiDisc = read == header.size && header[0x18] == 0x5D.toByte() &&
                        header[0x19] == 0x1C.toByte() && header[0x1A] == 0x9E.toByte() &&
                        header[0x1B] == 0xA3.toByte()
                    if (named || wiiDisc) found += "${apk.name}: ${entry.name}"
                }
            }
        }
        if (found.isNotEmpty()) {
            throw GradleException(
                "The APK must not contain the game's files, but has:\n  " + found.joinToString("\n  "))
        }
    }
}

androidComponents {
    onVariants { variant ->
        variant.sources.assets?.addGeneratedSourceDirectory(collectAssets, CollectAssets::outputDir)

        val name = variant.name.replaceFirstChar { it.uppercase() }
        val check = tasks.register<CheckApkHasNoGameFiles>("check${name}ApkHasNoGameFiles") {
            apkDir.set(variant.artifacts.get(SingleArtifact.APK))
            withGame.set(generatedDir != null)
        }
        tasks.matching { it.name == "assemble$name" }.configureEach { dependsOn(check) }

        variant.outputs.forEach { output ->
            val suffix = (if (generatedDir != null) "-own-game" else "") +
                (if (variant.buildType == "release") "" else "-${variant.buildType}")
            val impl = output as? com.android.build.api.variant.impl.VariantOutputImpl
            impl?.outputFileName?.set(output.versionName.map { "GWGRecomp-v$it-android$suffix.apk" })
        }
    }
}

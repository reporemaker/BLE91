package ch.remaker.ble91

import android.app.Application
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.zip.ZipFile

/// Flutter motoru ekrana değil uygulamaya ait: ekran kapanınca da Dart kodu çalışır (ön plan hizmetiyle).
class Ble91App : Application() {
    companion object {
        const val ENGINE_ID = "ble91"
        const val OLLEE_PACKAGE = "app.ollee.ollee_watch.ollee_watch"
        const val FIRMWARE_DIR = "assets/flutter_assets/assets/firmware/"
        const val MAX_IMAGE = 512 * 1024L
    }

    private lateinit var ring: Ringer
    private lateinit var installer: AppInstaller

    override fun onCreate() {
        super.onCreate()
        ring = Ringer(this)
        installer = AppInstaller(this)
        val engine = FlutterEngine(this)
        val m = engine.dartExecutor.binaryMessenger
        MethodChannel(m, "ble91/ring").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> { ring.start(); result.success(true) }
                "stop" -> { ring.stop(); result.success(null) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(m, "ble91/bg").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> result.success(startBg())
                "stop" -> { stopService(Intent(this, ConnectionService::class.java)); result.success(true) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(m, "ble91/ollee").setMethodCallHandler { call, result ->
            when (call.method) {
                "images" -> {
                    val board = call.argument<String>("board") ?: ""
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        // missing: Ollee uygulaması kurulu değil; read: paket okunamadı
                        val out: Any = try { olleeImages(board) ?: "missing" } catch (e: Exception) { "read" }
                        main.post { if (out is String) result.error(out, null, null) else result.success(out) }
                    }.start()
                }
                "store" -> result.success(
                    view("market://details?id=$OLLEE_PACKAGE") || view("https://play.google.com/store/apps/details?id=$OLLEE_PACKAGE"),
                )
                else -> result.notImplemented()
            }
        }
        MethodChannel(m, "ble91/update").setMethodCallHandler { call, result ->
            when (call.method) {
                "install" -> installer.install(call.arguments as? String ?: "") { result.success(it) }
                else -> result.notImplemented()
            }
        }
        // Bağlantı günlüğünü paylaşma (lib/app/share_text.dart): sistemin paylaşma penceresi, düz metin.
        MethodChannel(m, "ble91/share").setMethodCallHandler { call, result ->
            when (call.method) {
                "text" -> {
                    val send = Intent(Intent.ACTION_SEND)
                        .setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "")
                        .putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("subject") ?: "")
                    result.success(
                        try {
                            startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            true
                        } catch (e: Exception) {
                            false
                        },
                    )
                }
                else -> result.notImplemented()
            }
        }
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
    }

    private fun view(url: String): Boolean = try {
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    /// Resmi Ollee uygulamasının paketinden bu kartın yazılım görüntüleri (Ollee'nin dağıttığı dosya; biz dağıtmayız).
    /// Uygulama kurulu değilse null. Hangisinin kullanılacağına Dart tarafı imzalı biletle karar verir.
    private fun olleeImages(board: String): List<ByteArray>? {
        val info = try {
            packageManager.getApplicationInfo(OLLEE_PACKAGE, 0)
        } catch (e: PackageManager.NameNotFoundException) {
            return null
        }
        val out = mutableListOf<ByteArray>()
        val apks = listOf(info.sourceDir) + (info.splitSourceDirs?.toList() ?: emptyList())
        for (apk in apks) {
            ZipFile(apk).use { zip ->
                for (e in zip.entries()) {
                    val n = e.name
                    if (!n.startsWith(FIRMWARE_DIR) || !n.endsWith(".bin") || !n.contains("HW_$board") || e.size > MAX_IMAGE) continue
                    zip.getInputStream(e).use { out.add(it.readBytes()) }
                }
            }
        }
        return out
    }

    /// Android 12+ arka plandan ön plan hizmeti başlatılmasına izin vermez: hata olursa false (uygulama öndeyken yeniden denenir).
    private fun startBg(): Boolean = try {
        val i = Intent(this, ConnectionService::class.java)
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
        true
    } catch (e: Exception) {
        false
    }
}

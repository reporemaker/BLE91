package ch.remaker.ble91

import android.app.Application
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.io.File

/// Uygulamanın yeni sürümünü kurma (lib/app/app_update.dart, kanal 'ble91/update'). Dosyayı Dart indirir ve doğrular.
/// Onayı Android sorar; imza anahtarı kurulu uygulamanınkiyle aynı değilse Android reddeder.
/// Kurulum olursa süreç kapanır ve cevap gelmez. Cevaplar: aborted (vazgeçildi), storage (yer yok), refused.
class AppInstaller(private val app: Application) {
    private companion object {
        const val ACTION = "ch.remaker.ble91.INSTALL"
    }

    private val main = Handler(Looper.getMainLooper())
    private var pending: ((String) -> Unit)? = null
    private var current = -1

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, i: Intent) {
            if (i.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != current) return // eski oturum
            when (i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    @Suppress("DEPRECATION")
                    val ask = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                    try {
                        app.startActivity(ask!!.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    } catch (e: Exception) {
                        finish("refused")
                    }
                }
                PackageInstaller.STATUS_SUCCESS -> {}
                PackageInstaller.STATUS_FAILURE_ABORTED -> finish("aborted")
                PackageInstaller.STATUS_FAILURE_STORAGE -> finish("storage")
                else -> finish("refused")
            }
        }
    }

    init {
        val f = IntentFilter(ACTION)
        if (Build.VERSION.SDK_INT >= 33) app.registerReceiver(receiver, f, Context.RECEIVER_NOT_EXPORTED)
        else @Suppress("UnspecifiedRegisterReceiverFlag") app.registerReceiver(receiver, f)
    }

    private fun finish(r: String) {
        val p = pending
        pending = null
        p?.invoke(r)
    }

    fun install(path: String, done: (String) -> Unit) {
        finish("aborted") // önceki onay penceresi cevapsız kaldıysa
        pending = done
        current = -1
        Thread {
            try {
                val pi = app.packageManager.packageInstaller
                pi.mySessions.forEach { try { pi.abandonSession(it.sessionId) } catch (e: Exception) {} }
                val file = File(path)
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(app.packageName) // başka bir uygulamanın dosyası kurulmaz
                params.setSize(file.length())
                val id = pi.createSession(params)
                pi.openSession(id).use { s ->
                    s.openWrite("app", 0, file.length()).use { out ->
                        file.inputStream().use { it.copyTo(out, 1 shl 16) }
                        s.fsync(out)
                    }
                    val flags = PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                    val back = PendingIntent.getBroadcast(app, id, Intent(ACTION).setPackage(app.packageName), flags)
                    main.post { current = id }
                    s.commit(back.intentSender)
                }
            } catch (e: Exception) {
                val full = e is java.io.IOException && File(path).exists()
                main.post { finish(if (full) "storage" else "refused") }
            }
        }.start()
    }
}

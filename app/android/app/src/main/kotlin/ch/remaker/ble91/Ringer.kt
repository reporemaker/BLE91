package ch.remaker.ble91

import android.content.Context
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/// "Telefonu bul" (saatte PL): telefonun arama zil sesi; zil sesi "Yok" seçiliyse alarm, o da yoksa bildirim sesi (kullanıcı
/// kararı, 25 Aralık 2026). Alarm ses kanalından çalar: sessiz moddayken de duyulur (alarm ses seviyesi); titreşim tekrarlar.
/// Yeni izin yok: varsayılan sesler sistem adresinden (content://settings/system/...) açılır.
/// Flutter'ın SystemSound.alert'i Android'de ses çıkarmıyor; bu yüzden burada.
class Ringer(private val ctx: Context) {
    private var ringtone: Ringtone? = null

    private fun vibrator(): Vibrator =
        if (Build.VERSION.SDK_INT >= 31) (ctx.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        else @Suppress("DEPRECATION") (ctx.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator)

    /// Arama zil sesi, alarm, bildirim sırasıyla ilk seçili ve açılabilen ses; hiçbiri yoksa null (yalnız titreşim).
    private fun pick(): Ringtone? {
        for (type in intArrayOf(RingtoneManager.TYPE_RINGTONE, RingtoneManager.TYPE_ALARM, RingtoneManager.TYPE_NOTIFICATION)) {
            if (RingtoneManager.getActualDefaultRingtoneUri(ctx, type) == null) continue   // kullanıcı "Yok" seçmiş
            RingtoneManager.getRingtone(ctx, RingtoneManager.getDefaultUri(type))?.let { return it }
        }
        return null
    }

    fun start() {
        stop()
        ringtone = pick()?.apply {
            audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            if (Build.VERSION.SDK_INT >= 28) isLooping = true
            play()
        }
        val pattern = longArrayOf(0, 600, 400)
        val v = vibrator()
        if (Build.VERSION.SDK_INT >= 26) v.vibrate(VibrationEffect.createWaveform(pattern, 0))
        else @Suppress("DEPRECATION") v.vibrate(pattern, 0)
    }

    fun stop() {
        ringtone?.stop()
        ringtone = null
        vibrator().cancel()
    }
}

package ch.remaker.ble91

import io.flutter.embedding.android.FlutterActivity

/// Ekran, uygulamayla (Ble91App) birlikte açılan Flutter motorunu kullanır: ekran kapatılınca motor
/// durmaz, arka plan hizmeti çalışırken saatin olayları (HTTP, telefonu bul) karşılanmaya devam eder.
class MainActivity : FlutterActivity() {
    override fun getCachedEngineId(): String = Ble91App.ENGINE_ID
    override fun shouldDestroyEngineWithHost(): Boolean = false
}

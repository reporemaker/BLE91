import Cocoa
import FlutterMacOS
import os.log

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Tasarım 390 x 844 noktalık telefon ekranına göre yapıldı; Mac'te arayüz 0,8 ölçekle çizilir (lib/ui/desk_scale.dart).
    // Varsayılan pencere 312 x 640 nokta = 390 x 800 mantıksal: başlığın üstündeki boşluk kısalır, hiçbir düzenleyici
    // ekranı kaymaz, başlık küçülmez. Daha kısa pencerede (en az 288 x 560) düzenleyiciler kayar; daha uzun pencerede
    // liste ekranları uzar (lib/ui/page.dart).
    self.setContentSize(NSSize(width: 312, height: 640))
    self.contentMinSize = NSSize(width: 288, height: 560)
    self.title = "BLE91"

    RegisterGeneratedPlugins(registry: flutterViewController)
    let channel = FlutterMethodChannel(name: "ble91/mac", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "lock": result(MacLock.lock())
      case "awake":
        MacLock.keepAwake(call.arguments as? Bool ?? false)
        result(nil)
      case "log":
        os_log("%{public}@", call.arguments as? String ?? "")
        result(nil)
      case "noBackup":
        result(Backup.exclude(call.arguments as? String ?? ""))
      case "reveal":
        // Bağlantı günlüğü: dosya Finder'da seçili açılır (lib/app/mac_lock.dart reveal).
        let path = call.arguments as? String ?? ""
        guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
          result(false)
          return
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        result(true)
      case "open":
        // Yeni sürümün yayın sayfası (lib/app/mac_lock.dart open): yalnız https.
        guard let url = URL(string: call.arguments as? String ?? ""), url.scheme == "https" else {
          result(false)
          return
        }
        result(NSWorkspace.shared.open(url))
      default: result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}

/// Saatten ya da uzaklaşınca oturum kilidi (lib/app/mac_lock.dart). Yalnız kilitler; açmak parola ister.
enum MacLock {
  /// macOS'ta "şimdi kilitle" için açık bir arayüz yok. Kilit ekranı araçlarının kullandığı sistem işlevi
  /// (login.framework, SACLockScreenImmediate) önce denenir; bulunamazsa ekran uyutulur (Sistem Ayarları'nda
  /// "uykudan sonra hemen parola iste" açıksa kilitler). Korumalı alan (sandbox) kapalı olmalı.
  static func lock() -> Bool {
    if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
       let sym = dlsym(h, "SACLockScreenImmediate") {
      typealias Fn = @convention(c) () -> Int32
      _ = unsafeBitCast(sym, to: Fn.self)()
      return true
    }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    p.arguments = ["displaysleepnow"]
    do { try p.run(); return true } catch { return false }
  }

  /// Kilit seçenekleri açıkken App Nap kapalıdır ve pencere kapanınca uygulama çıkmaz (AppDelegate).
  private(set) static var awake = false
  private static var activity: NSObjectProtocol?
  static func keepAwake(_ on: Bool) {
    awake = on
    if on, activity == nil {
      activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Saat uzaklaşınca Mac'i kilitlemek için bağlantı izleniyor")
    } else if !on, let a = activity {
      ProcessInfo.processInfo.endActivity(a)
      activity = nil
    }
  }
}

/// Eşleşme anahtarları (peers.json) Time Machine yedeğine girmez (lib/kernel/peer_store.dart, lib/app/mac_lock.dart).
/// Öznitelik dosyanın kendisinde durur; atomik yazma (yeniden adlandırma) taşımayabilir, Dart her yazmadan sonra çağırır.
enum Backup {
  static func exclude(_ path: String) -> Bool {
    if path.isEmpty { return false }
    var url = URL(fileURLWithPath: path)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    do { try url.setResourceValues(values); return true } catch { return false }
  }
}

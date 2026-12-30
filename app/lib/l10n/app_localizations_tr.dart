// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get tabWatch => 'Saat';

  @override
  String get tabFaces => 'Yüzler';

  @override
  String get tabSettings => 'Ayarlar';

  @override
  String get commonOn => 'Açık';

  @override
  String get commonOff => 'Kapalı';

  @override
  String get valueOn => 'açık';

  @override
  String get valueOff => 'kapalı';

  @override
  String get commonCancel => 'Vazgeç';

  @override
  String get commonContinue => 'Devam et';

  @override
  String get actionSearchAgain => 'Yeniden ara';

  @override
  String get actionRetry => 'Yeniden dene';

  @override
  String get actionStartOver => 'Baştan dene';

  @override
  String get actionWriteToWatch => 'Saate yaz';

  @override
  String get actionInstallSoftware => 'Yazılımı yükle';

  @override
  String get actionOpenSettings => 'Ayarları aç';

  @override
  String get statusWriting => 'Yazılıyor';

  @override
  String valueToday(String time) {
    return 'bugün $time';
  }

  @override
  String valueYesterday(String time) {
    return 'dün $time';
  }

  @override
  String valueDays(int days) {
    return '$days gün';
  }

  @override
  String valueBattery(String percent, int days) {
    return '$percent, $days gün';
  }

  @override
  String valueMillivolts(String value) {
    return '$value mV';
  }

  @override
  String valueMicroamps(String value) {
    return '$value µA';
  }

  @override
  String get valueNone => 'yok';

  @override
  String get valueWorking => 'çalışıyor';

  @override
  String get searchTitle => 'Aranıyor';

  @override
  String get lostTitle => 'Saat\nyok.';

  @override
  String get a11yWatchConnected => 'Saat bağlı';

  @override
  String get a11yWatchNotConnected => 'Saat bağlı değil';

  @override
  String a11yDecrease(String label) {
    return '$label: azalt';
  }

  @override
  String a11yIncrease(String label) {
    return '$label: artır';
  }

  @override
  String get a11ySaved => 'Saate yazıldı.';

  @override
  String get a11yTabs => 'Bölümler';

  @override
  String get pairIdleTitle => 'Saatini\nbağla';

  @override
  String get pairIdleBody => 'Saati doğru tut, pili gör, yazılımı güncelle. Hesap gerekmez.';

  @override
  String get pairIdleAction => 'Saati ara';

  @override
  String get pairDeniedTitle => 'İzin\nkapalı.';

  @override
  String get pairDeniedBody => 'Saati bulmak için Bluetooth izni gerekiyor.';

  @override
  String get btOffTitle => 'Bluetooth';

  @override
  String get pairBtOffBody => 'Telefonunda Bluetooth kapalı. Açınca arama kendiliğinden başlar.';

  @override
  String get pairSearchBody => 'Saati telefonun yanına getir.';

  @override
  String get pairFoundTitle => 'Bulundu.';

  @override
  String get deviceNear => 'hemen yanında';

  @override
  String get deviceFar => 'biraz uzakta';

  @override
  String get pairPickTitle => 'Hangisi?';

  @override
  String get pairAllow1Title => '00’a\ngeç.';

  @override
  String pairAllow1Body(String chip) {
    return 'Saatin sol alt tuşuna, ekranda $chip görünene kadar bas.';
  }

  @override
  String get pairAllow1Action => '00 göründü';

  @override
  String get pairAllow2Title => 'Basılı\ntut.';

  @override
  String pairAllow2Body(String chip) {
    return 'Sol üst tuşu 2 saniye tut. Ekranda $chip yazar.';
  }

  @override
  String get pairAllow2Action => 'bL OPEn yazdı';

  @override
  String get pairAllow2NoWindow => 'bL OPEn yazmıyor';

  @override
  String get pairCodeTitle => 'Kodu\nyaz.';

  @override
  String get pairCodeBody => 'Saatte 6 haneli bir kod göründü. Aynısını buraya yaz. Uygulama kodu göstermez, yalnız denetler.';

  @override
  String get pairEnterCodeHint => 'Saatteki 6 haneli kod';

  @override
  String get pairConfirmAction => 'Onayla';

  @override
  String get pairConnectTitle => 'Bağlanıyor';

  @override
  String get pairConnectBody => 'Saat kodu hazırlıyor. Saati yakında tut.';

  @override
  String get pairWindowTitle => 'Pencere\nkapalı.';

  @override
  String pairWindowHint(String chip) {
    return 'Saatte 00 yüzünde L’ye uzun bas. Ekranda $chip yazınca kod gelir.';
  }

  @override
  String get pairPressAOnWatch => 'Doğru.\nA’ya bas.';

  @override
  String pairPressABody(String chip) {
    return 'Saatin sağındaki A tuşuna bas. Eşleşince saatte 2 saniye $chip yazar.';
  }

  @override
  String get pairCodeWrongTitle => 'Kod\ntutmadı.';

  @override
  String get pairCodeWrongBody =>
      'Deneme bitti: uygulama bağlantıyı kesti, saat de pencereyi kapattı. Kapanmadıysa saatte M’ye bas. Yeniden denemek için L’ye yeniden uzun bas.';

  @override
  String get pairRetryAction => 'Yeniden dene';

  @override
  String get pairAbortTitle => 'Olmadı.';

  @override
  String get pairAbortBody => 'Saatte M’ye bas, saatteki kodu onaylama.';

  @override
  String get pairWhyWindow => 'Saatte pencere 2 dakika içinde açılmadı.';

  @override
  String get pairWhyPress => 'A’ya 1 dakika içinde basılmadı.';

  @override
  String get pairWhyRejected => 'Saat denemeyi kabul etmedi ya da cevabı tutmadı.';

  @override
  String get pairWhyConnection => 'Saatle bağlantı kurulamadı ya da koptu.';

  @override
  String pairWhyStore(String chip) {
    return 'Eşleşme bu cihaza kaydedilemedi, ama saat kaydetmiş olabilir. Saatteki kayıtları silmek istersen 00 yüzünde A’ya uzun bas, $chip sorulunca A ile onayla; saat bütün cihazları unutur.';
  }

  @override
  String get pairMaybeOldKernel => 'Saatte eski yazılım olabilir';

  @override
  String get pairOldTitle => 'Eski\nyazılım.';

  @override
  String pairOldBody(String chip) {
    return 'Saatteki yazılım bu uygulamadan eski, yeni eşleşmeyi bilmiyor. Saatte L ile A’yı birlikte 5 saniye basılı tut; ekranda $chip yazınca yazılımı buradan yükle.';
  }

  @override
  String get pairOldAction => 'bOOt yazdı';

  @override
  String get pairPairedTitle => 'Eşleşti.';

  @override
  String get pairPairedBody => 'Saat bu cihazı tanıdı. Bağlantı yeniden kuruluyor; birkaç saniye sürebilir.';

  @override
  String get pairUnknownTitle => 'Yeniden\neşleştir.';

  @override
  String get pairUnknownBody => 'Saat sıfırlanmış ya da bu cihazı unutmuş. Yeniden eşleştir.';

  @override
  String get pairAuthFailBody => 'Saat bu cihazın anahtarını doğrulamadı: iki taraftaki kayıtlar uyuşmuyor. Yeniden eşleştir.';

  @override
  String get pairAgainAction => 'Eşleştir';

  @override
  String get otherWatchTitle => 'Başka\nsaat.';

  @override
  String get otherWatchBody =>
      'Bulunan BLE91 saati bu cihazın eşleştiği saat değil. Kendi saatini yakına getir. Bu saati kullanmak için önce Ayarlar’da saati unut.';

  @override
  String bleFaultPeerRemoved(int code) {
    return 'Bu cihaz saatle eski bir Bluetooth eşleşmesini hatırlıyor, saat ise silmiş (kod $code). Cihazın Bluetooth ayarlarında saati unut, sonra yeniden dene.';
  }

  @override
  String bleFaultTimeout(int code) {
    return 'Saat zamanında cevap vermedi (kod $code). Saati yakına getir.';
  }

  @override
  String bleFaultAuth(int code) {
    return 'Bluetooth şifrelemesi kurulamadı (kod $code). Cihaz saatin eski eşleşmesini hatırlıyor olabilir; Bluetooth ayarlarında saati unut.';
  }

  @override
  String bleFaultRefused(int code) {
    return 'Bluetooth bağlantıyı reddetti (kod $code). Bluetooth’u kapatıp aç, sonra yeniden dene.';
  }

  @override
  String bleFaultOther(int code) {
    return 'Bluetooth bağlantıyı kurmadı (kod $code).';
  }

  @override
  String get pairSyncTitle => 'Son\nadım';

  @override
  String get pairSyncBody => 'Saat ayarlanıyor, pil okunuyor.';

  @override
  String get pairDoneTitle => 'Bağlandı.';

  @override
  String pairDoneBody(String percent, int days) {
    return 'Saat ayarlandı. Pil $percent, yaklaşık $days gün gider.';
  }

  @override
  String get pairDoneBodyNoBattery => 'Saat ayarlandı.';

  @override
  String pairLostBody(String chip) {
    return 'Saatin camına parmağınla 3 kez tıklat. $chip yazınca yeniden ara.';
  }

  @override
  String get pairLostMaybeBusy => 'Başka cihaza bağlı olabilir';

  @override
  String get pairBusyTitle => 'Saat\nmeşgul.';

  @override
  String get pairBusyBody => 'Saat aynı anda tek cihaza bağlanır. Öbür cihazda Bluetooth’u kapat.';

  @override
  String get pairNoWindowTitle => 'Önce\n00.';

  @override
  String pairNoWindowBody(String chip) {
    return 'Sol alt tuş her basışta ekranı değiştirir. $chip gelince dur, sol üst tuşu basılı tut.';
  }

  @override
  String get pairNoWindowBoot => 'Ekranda bOOt yazıyor';

  @override
  String get pairBootBody => 'Saat yazılım bekliyor. Bağlamadan, buradan yükleyebilirsin.';

  @override
  String get pairStockTitle => 'Ollee\nyazılımı.';

  @override
  String get pairStockBody =>
      'Bu saatte Ollee\'nin kendi yazılımı var. BLE91\'in yazılımı kurulabilir. Önce saatin kartına bakılır; şimdilik saatte bir şey değişmez.';

  @override
  String get pairStockAction => 'Kartı denetle';

  @override
  String get pairStockCheckTitle => 'Bakılıyor.';

  @override
  String get pairStockCheckBody => 'Saatin kart sürümü okunuyor. Saati telefonun yanında tut.';

  @override
  String get pairStockConfirmTitle => 'Silinsin\nmi?';

  @override
  String pairStockConfirmBody(String board) {
    return 'Kart $board: BLE91 kurulabilir. Saatteki Ollee yazılımı ve bütün ayarlar silinir.';
  }

  @override
  String get pairStockConfirmAction => 'Sil ve kur';

  @override
  String get pairStockWrongTitle => 'Bu kart\nolmaz.';

  @override
  String pairStockWrongBody(String board, String supported) {
    return 'Kartın sürümü $board. BLE91 yalnız $supported kartında denendi. Saate hiçbir şey yüklenmedi.';
  }

  @override
  String get pairStockInstallTitle => 'Kuruluyor.';

  @override
  String pairStockInstallBody(String percent) {
    return 'Yüklenen: $percent. Saati telefonun yanında tut, uygulamayı kapatma.';
  }

  @override
  String get pairStockFailTitle => 'Olmadı.';

  @override
  String get pairStockFailBody => 'Saat değişmedi. Başka bir telefona bağlı olmadığına bak, sonra yeniden dene.';

  @override
  String a11yStepNow(int step, String name) {
    return 'Adım $step/4: $name';
  }

  @override
  String get a11yStepFind => 'saati ara';

  @override
  String get a11yStepPrepare => 'saati hazırla';

  @override
  String get a11yStepCode => 'kodu gir';

  @override
  String get a11yStepSet => 'saati ayarla';

  @override
  String get a11yStepsAllDone => 'Dört adım da tamam.';

  @override
  String a11yStepsDone(int done) {
    return '4 adımdan $done tamam.';
  }

  @override
  String get a11yStepsNone => 'Henüz başlanmadı.';

  @override
  String get homeConnectedTitle => 'Bağlı.';

  @override
  String get rowTimeSync => 'Saat ayarı';

  @override
  String get rowBattery => 'Pil';

  @override
  String get rowLostScreen => 'Kayıp ekranı';

  @override
  String get valueNoNumber => 'numara yok';

  @override
  String get valueNumberSaved => 'numara kayıtlı';

  @override
  String get homeAddNumberAction => 'Kayıp ekranına numara yaz';

  @override
  String actionInstallVersion(String version) {
    return '$version sürümünü yükle';
  }

  @override
  String get homeLowTitle => 'Pil\naz.';

  @override
  String homeLowBody(int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: 'Yaklaşık $days gün kaldı.', zero: 'Bir günden az kaldı.');
    return '$_temp0 Saate CR2016 pil takılır.';
  }

  @override
  String get homeSearchBody => 'Saat yakındaysa birkaç saniyede bağlanır.';

  @override
  String get homeOffTitle => 'Bağlı\ndeğil.';

  @override
  String get rowLastConnection => 'Son bağlantı';

  @override
  String get rowBatteryLastRead => 'Son okunan pil';

  @override
  String get rowNotConnecting => 'Bağlanmıyor mu?';

  @override
  String homeHelpBody(String chip) {
    return 'Saat yanındaysa camına 3 kez tıklat. $chip yazınca yeniden ara. 5 tıklatma Bluetooth’u kapatır.';
  }

  @override
  String get homeBtOffBody => 'Telefonunda Bluetooth kapalı. Açınca saat kendiliğinden bağlanır.';

  @override
  String get homeBootBody => 'Saat yazılım bekliyor. Son sürüm telefonda hazır.';

  @override
  String get syncTitle => 'Ayarlı.';

  @override
  String syncBody(String when) {
    return 'Saat her bağlantıda telefonun saatine ayarlanır. Son ayar $when.';
  }

  @override
  String get syncAction => 'Şimdi ayarla';

  @override
  String get batteryBody => 'Tahmindir. Kalan gün, son 4 günün ortalama harcamasından hesaplanır; ilk pil bitince saat hesabını düzeltir.';

  @override
  String get rowCharge => 'Doluluk';

  @override
  String get rowVoltage => 'Gerilim';

  @override
  String get rowAverageDraw => 'Ortalama tüketim';

  @override
  String get upToDateTitle => 'Saat güncel.';

  @override
  String get rowLastCheck => 'Son kontrol';

  @override
  String get actionCheckAgain => 'Yeniden kontrol et';

  @override
  String get aboutWatchOkTitle => 'Sağlam.';

  @override
  String get aboutWatchBadTitle => 'Arızalı.';

  @override
  String get rowBoard => 'Kart sürümü';

  @override
  String get rowCrystal => 'Kristal';

  @override
  String get rowCrashes => 'Çökme';

  @override
  String get rowStorage => 'Bellek';

  @override
  String valueBytesUsed(int bytes) {
    return '$bytes bayt dolu';
  }

  @override
  String get rowKnock => 'Cama tıklatma';

  @override
  String updateReadyTitle(String version) {
    return '$version\nhazır.';
  }

  @override
  String get updateReadyBody => 'Yüklerken saat 2 dakika kullanılamaz; ayarların kalır.';

  @override
  String get updateRunTitle => 'Yükleniyor';

  @override
  String updateRunBody(String chip) {
    return 'Saati telefonun yanında tut. Bitene kadar saatte $chip yazar.';
  }

  @override
  String get updateDoneTitle => 'Yüklendi.';

  @override
  String updateDoneBody(String version) {
    return 'Saat $version ile açıldı. Ayarların yerinde.';
  }

  @override
  String get updateFailTitle => 'Yarıda\nkaldı.';

  @override
  String updateFailBody(String chip) {
    return 'Saat bozulmadı; $chip ekranında bekliyor. Telefonun yanına getir, yazılım baştan yüklenir.';
  }

  @override
  String restoreHalfwayBody(String chip) {
    return 'Saat bozulmadı; $chip ekranında bekliyor. Telefonun yanına getir, Ollee\'nin yazılımı baştan yüklenir.';
  }

  @override
  String get restoreHalfwayAction => 'Ollee yazılımını yükle';

  @override
  String get restoreHalfwayBle91 => 'BLE91\'i yükle';

  @override
  String get actionInstallAgain => 'Yeniden yükle';

  @override
  String get facesBody => 'Saatte sol alt tuşa kısa basınca bu sırayla gezilir.';

  @override
  String get faceClock => 'Saat';

  @override
  String get faceAlarm => 'Alarm';

  @override
  String get faceCountdown => 'Geri sayım';

  @override
  String get faceSleep => 'Ekran uykusu';

  @override
  String get faceInfo => 'Info';

  @override
  String get format24 => '24 saat';

  @override
  String get format12 => '12 saat';

  @override
  String get rowFormat => 'Biçim';

  @override
  String get langTurkish => 'Türkçe';

  @override
  String get langEnglish => 'İngilizce';

  @override
  String get langGerman => 'Almanca';

  @override
  String get alarmOffTitle => 'Kapalı.';

  @override
  String rowAlarmWithTime(String time) {
    return 'Alarm, $time';
  }

  @override
  String get rowChime => 'Saat başı sinyali';

  @override
  String get actionChangeAlarmTime => 'Alarm saatini değiştir';

  @override
  String get a11yAlarmTime => 'Alarm saati';

  @override
  String get a11yCountdownTime => 'Geri sayım süresi';

  @override
  String get unitHour => 'Saat';

  @override
  String get unitMinute => 'Dakika';

  @override
  String get unitSecond => 'Saniye';

  @override
  String get countdownBody => 'Geri sayımın süresi. Kronometrenin ayarı yok.';

  @override
  String get sleepOff => 'Kapalı';

  @override
  String get sleepNight => 'Gece';

  @override
  String get sleepAlways => 'Hep';

  @override
  String get sleepOffTitle => 'Kapalı.';

  @override
  String get sleepNightTitle => 'Gece.';

  @override
  String get sleepAlwaysTitle => 'Hep.';

  @override
  String get valueSleepOff => 'kapalı';

  @override
  String get valueSleepNight => 'gece';

  @override
  String get valueSleepAlways => 'hep';

  @override
  String get sleepOffBody => 'Ekran hiç kapanmaz.';

  @override
  String get sleepNightBody => '23:00 ile 07:00 arasında, tuşa basılmayınca ekran kapanır.';

  @override
  String get sleepAlwaysBody => 'Tuşa basılmayınca ekran gece gündüz kapanır.';

  @override
  String get rowSleepDelay => 'Süre (sn)';

  @override
  String get writeFailedInline => 'Yazılamadı. Saat cevap vermedi.';

  @override
  String get lostNoneTitle => 'Numara\nyok.';

  @override
  String lostBody(String after) {
    return 'Açıkken: saat $after boyunca telefonuna ya da bilgisayarına bağlanamazsa kayıp ekranı kendiliğinden açılır ve bu numarayı gösterir. Yeniden bağlanınca kapanır. Saatin Bluetooth\'unu kapattığın süre sayılmaz; saat yeniden başlarsa (pil değişimi, güncelleme) $after baştan sayılır.';
  }

  @override
  String get actionAddNumber => 'Numara yaz';

  @override
  String get lostSavedTitle => 'Kayıtlı.';

  @override
  String get rowNumber => 'Numara';

  @override
  String get actionChangeNumber => 'Numarayı değiştir';

  @override
  String get numberTitle => 'Numara?';

  @override
  String get numberHint => 'Yalnız rakam, + ve boşluk.';

  @override
  String get a11yLostNumber => 'Kayıp ekranı numarası';

  @override
  String offBody(String when) {
    return 'Saat bağlı değil. Son okuma $when.';
  }

  @override
  String get writeFailTitle => 'Olmadı.';

  @override
  String get writeFailBody => 'Saat cevap vermedi. Ayar değişmedi.';

  @override
  String get oldFwTitle => 'Yazılım\neski.';

  @override
  String get oldFwBody => 'Saatteki yazılım bu ayarı telefondan almıyor. Saatte tuşlarla değiştir ya da yazılımı güncelle.';

  @override
  String get actionUpdateSoftware => 'Yazılımı güncelle';

  @override
  String get rowBackground => 'Arka planda bağlı kal';

  @override
  String get rowUpdateCheck => 'Güncelleme kontrolü';

  @override
  String get rowNotifications => 'Bildirimler';

  @override
  String valueCountOn(int count) {
    return '$count açık';
  }

  @override
  String get rowAboutApp => 'Uygulama hakkında';

  @override
  String get rowDeveloper => 'Geliştirici';

  @override
  String get rowWebsite => 'Web sitesi';

  @override
  String get rowGithub => 'GitHub';

  @override
  String get actionForgetWatch => 'Saati unut';

  @override
  String notifCountTitle(int count) {
    return '$count açık.';
  }

  @override
  String get notifNoneTitle => 'Kapalı.';

  @override
  String get notifLow => 'Pil az';

  @override
  String get notifNew => 'Yeni yazılım';

  @override
  String get notifLost => 'Saat kayıp';

  @override
  String get valueCheckOff => 'güncelleme kontrolü kapalı';

  @override
  String get aboutAppTitle => 'BLE91.';

  @override
  String get aboutAppBody =>
      'BLE91, F-91W\'nin içindeki Ollee Watch One kartı için yazılmış saat yazılımı ve uygulamasıdır. Çekirdek, açık kaynak ollee-mip (MIT) üzerine kuruldu. Hesap, sunucu ve izleme yok. Yeni sürüm için günde bir kez GitHub\'a bakar; Ayarlar, Bağlantı\'da kapatılır. Teşekkürler: kart için Gregor Simeonov\'a (Ollee), çekirdeğin temeli için ollee-mip\'e (Gyle Bugaoan).';

  @override
  String get rowFirmwareLicence => 'Saat yazılımının lisansı';

  @override
  String get rowLinkLog => 'Bağlantı günlüğü';

  @override
  String get rowLicences => 'Açık kaynak lisansları';

  @override
  String get linkLogTitle => 'Günlük.';

  @override
  String get linkLogBody => 'Saatle bağlantının olayları bu cihazda bir dosyaya yazılır. Bir sorun olursa dosyayı gönder. Kod ve anahtar yazılmaz.';

  @override
  String get linkLogEmpty => 'Henüz kayıt yok.';

  @override
  String get actionShare => 'Paylaş';

  @override
  String get actionShowInFinder => 'Finder’da göster';

  @override
  String get forgetTitle => 'Saati\nunut?';

  @override
  String get forgetBody => 'Bu cihaz saati unutur, saat de bu cihazın kaydını siler. Saatteki ayarlar kalır; yeniden bağlamak için eşleşme baştan yapılır.';

  @override
  String get forgetNoteTitle => 'Saat\nbiliyor.';

  @override
  String forgetNoteBody(String chip) {
    return 'Saate ulaşılamadı: saat bu cihazın kaydını tutmaya devam ediyor. Silmek istersen saatte 00 yüzünde A’ya uzun bas, $chip sorulunca A ile onayla; saat bütün cihazları unutur. Devam edince bu cihaz saati unutur.';
  }

  @override
  String get forgetBusy => 'Siliniyor';

  @override
  String get a11yBackEdit => 'düzenleme';

  @override
  String get restoreRow => 'Resmi Ollee yazılımına dön';

  @override
  String get restoreTitle => 'Resmi yazılıma dönülsün mü?';

  @override
  String get restoreBody =>
      'Saat Ollee\'nin kendi yazılımına döner. BLE91, modlar ve saatteki bütün ayarlar silinir; bu uygulama saate bir daha bağlanamaz. BLE91\'e geri dönmek için saati bu uygulamayla yeniden kurabilirsin.';

  @override
  String get restoreNeedFile => 'Bu cihazdan geri dönülemez. Android telefona BLE91\'i ve Ollee uygulamasını kur, saati orada eşleştir ve bu sayfayı aç.';

  @override
  String get restoreFileRow => 'Dönüş dosyası';

  @override
  String get restoreReady => 'Hazır';

  @override
  String get restoreMissing => 'Seç';

  @override
  String get restoreAction => 'Resmi yazılıma dön';

  @override
  String get restoreDoneTitle => 'Saat resmi yazılımda';

  @override
  String get restoreDoneBody => 'Ollee\'nin yazılımı yüklendi. Devam edince bu uygulama saati unutur; saati Ollee\'nin uygulamasıyla kullanabilirsin.';

  @override
  String get restoreFileBad => 'Bu bir dönüş dosyası değil ya da bu saatin kartı için değil.';

  @override
  String get restoreOlleeRow => 'Ollee uygulamasından al';

  @override
  String get restoreOlleeBusy => 'Okunuyor';

  @override
  String get restoreNeedOllee => 'Bunun için Ollee\'nin yazılımı gerekir. BLE91 onu bu telefondaki Ollee uygulamasından alır ve bir kopyasını saklar.';

  @override
  String get restoreOlleeNoApp => 'Telefonda Ollee uygulaması yok. Play Store\'dan kur, sonra yeniden dene. Uygulamayı açman gerekmez.';

  @override
  String restoreOlleeNoMatch(String chip) {
    return 'Ollee uygulamasındaki sürüm farklı. BLE91\'i güncelle. Olmazsa saatte L ve A\'yı 5 saniye tut; $chip yazınca Ollee uygulamasından yükle.';
  }

  @override
  String get restoreOlleeFail => 'Ollee uygulaması okunamadı. Yeniden dene.';

  @override
  String get rowWatchSoftware => 'Saat yazılımı';

  @override
  String get rowInApp => 'Telefonda hazır';

  @override
  String get rowAppVersion => 'Uygulama sürümü';

  @override
  String get rowNewVersion => 'Yeni sürüm';

  @override
  String get rowVersions => 'Sürümler';

  @override
  String get rowUpdateAvailable => 'Güncelleme var';

  @override
  String valueWatchUpdate(String version) {
    return 'saat $version';
  }

  @override
  String get updateAvailableTitle => 'Güncelleme var.';

  @override
  String get valueUpdateAvailable => 'güncelleme var';

  @override
  String a11yBack(String target) {
    return 'Geri: $target';
  }

  @override
  String valueDateTime(String date, String time) {
    return '$date, $time';
  }

  @override
  String get menuMain => 'Ana menü';

  @override
  String get menuSecond => 'İkinci menü';

  @override
  String get a11yMenus => 'Saatin menüleri';

  @override
  String get menu2EmptyBody => 'İkinci menü boş.';

  @override
  String get menu2Body => 'Saatte sol alt tuşu basılı tutunca açılır.';

  @override
  String get commonBack => 'Geri';

  @override
  String get rowTheme => 'Tema';

  @override
  String get themeLight => 'Açık';

  @override
  String get themeDark => 'Koyu';

  @override
  String get rowLanguage => 'Uygulama dili';

  @override
  String get langSystem => 'Telefonun dili';

  @override
  String get langSystemTitle => 'Telefonla\naynı.';

  @override
  String get languageBody => 'Saatin dili de bu dil olur, gün adları dahil. Türkçe, İngilizce ve Almanca dışındaki dillerde İngilizce kullanılır.';

  @override
  String get rowConnection => 'Bağlantı';

  @override
  String get valueBackgroundOn => 'arka planda';

  @override
  String get valueBackgroundOff => 'yalnız açıkken';

  @override
  String get connBgTitle => 'Hep\nbağlı.';

  @override
  String get connFgTitle => 'Açıkken\nbağlı.';

  @override
  String get connBgBody => 'Uygulama kapalıyken de saate bağlanır ve saati ayarlar.';

  @override
  String get connFgBody => 'Saat yalnız uygulama açıkken bağlanır.';

  @override
  String get menuModes => 'Modlar';

  @override
  String a11yMenuFill(int used, int max) {
    return '$max yerden $used tanesi dolu';
  }

  @override
  String get valueFixed => 'sabit';

  @override
  String get menuPlusOne => '+1';

  @override
  String get a11yOutsideSlots => 'menü yerlerinden sayılmaz';

  @override
  String get valueNotInstalled => 'yüklü değil';

  @override
  String get modesBody => 'Saatteki ve saate eklenebilecek bütün modlar. Birine dokun, yerini seç.';

  @override
  String get modNotInstalledTitle => 'Saatte\nyok.';

  @override
  String get modInstallBody => 'Bir menü seç: mod saate eklenir ve o menünün sonuna girer.';

  @override
  String get modBothFull => 'İki menü de dolu. Önce bir modu menüden çıkar.';

  @override
  String menuFullNamed(String menu, int used, int max) {
    return '$menu dolu ($used/$max). Önce bir modu menüden çıkar.';
  }

  @override
  String menuFill(String menu, int used, int max) {
    return '$menu $used/$max';
  }

  @override
  String get menuAddHint => 'Mod eklemek için Modlar’a git.';

  @override
  String get addedToMain => 'Ana menüye eklendi.';

  @override
  String get addedToSecond => 'İkinci menüye eklendi.';

  @override
  String get statusAdding => 'Ekleniyor';

  @override
  String get addPlaceFailBody => 'Mod saatte ama menüye girmedi; şimdilik kapalı. Yeniden denersen yalnız menüye eklenir.';

  @override
  String get mod00MoveBody => 'Saat bunu eski yerleşimden ikinci menüde tutuyor. Sonraki yazmada ana menüye geçer.';

  @override
  String get lostOffTitle => 'Kapalı.';

  @override
  String get lostOffBody => 'Kapalıyken saat kayıp ekranını hiç açmaz.';

  @override
  String get lostNeedNumberBody => 'Numara girilene kadar kayıp ekranı açık olsa bile devreye girmez.';

  @override
  String get lostAlwaysOnBody => 'Bu saat yazılımında kayıp ekranı hep açık; kapatmak için saatin yazılımını güncelle.';

  @override
  String get lostAfter36h => '36 saat';

  @override
  String get lostAfter5d => '5 gün';

  @override
  String get valueLostReading => 'okunuyor';

  @override
  String get valueLostUnknown => 'bilinmiyor';

  @override
  String get lostOnFailBody => 'Numara saate yazıldı ama kayıp ekranı açılamadı; kapalı olabilir. Kayıp ekranı sayfasında Açık’a bas.';

  @override
  String get totpOffFailBody =>
      '2FA kodları saatte kapalı ya da durmuş, bu yüzden hesap eklenmedi. Kapalıysa 2FA kodlarının sayfasında Yeri’nden bir menü seç; durmuşsa aynı sayfada yeniden başlat. Sonra yeniden dene.';

  @override
  String get menuMode => 'Mod';

  @override
  String a11yMoveUp(String label) {
    return 'Yukarı taşı: $label';
  }

  @override
  String a11yMoveDown(String label) {
    return 'Aşağı taşı: $label';
  }

  @override
  String a11yPosition(String label, int position) {
    return '$label, $position. sıra';
  }

  @override
  String get menuEditHint => 'Sırayı değiştirmek için satırın başındaki çizgileri basılı tutup sürükle.';

  @override
  String get actionRemoveFromMenu => 'Menüden kaldır';

  @override
  String a11yRemoveFromMenu(String label) {
    return 'Menüden kaldır: $label';
  }

  @override
  String a11yDragHandle(String label) {
    return 'Sürükleyerek taşı: $label';
  }

  @override
  String a11yRemovedFromMenu(String label) {
    return 'Menüden kaldırıldı: $label';
  }

  @override
  String a11yRowValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get valueInMain => 'ana menü';

  @override
  String get valueInSecond => 'ikinci menü';

  @override
  String get valueWhenLost => 'kayıpken';

  @override
  String get modMainTitle => 'Ana\nmenüde.';

  @override
  String get modSecondTitle => 'İkinci\nmenüde.';

  @override
  String get modOffTitle => 'Kapalı.';

  @override
  String get modOffBody =>
      'Saatte yüklü ve ayarları kayıtlı, ama hiçbir menüde değil; çalışmaz ve menüde yer tutmaz. Bir menüye eklediğinde kaldığı yerden çalışır.';

  @override
  String get modOffAlarmBody =>
      'Ayarları saatte kayıtlı, ama hiçbir menüde değil; alarmlar ve saat başı çan çalmaz, saatteki simgeleri de söner. Alarm saatleri kayıtlı kalır; bir menüye eklediğinde yine çalarlar. Menüde yer tutmaz.';

  @override
  String get modOffAlarmOldBody => 'Ayarları saatte kayıtlı ve hiçbir menüde değil, ama alarmlar ve saat başı çan çalmaya devam eder. Menüde yer tutmaz.';

  @override
  String get modOffCountdownBody =>
      'Ayarları saatte kayıtlı, ama hiçbir menüde değil; kronometre ve geri sayım duraklar, sıfırlanmaz. ST bir menüye dönünce kaldıkları yerden sürerler. Kapalıyken uygulamadan da başlatılamazlar. Menüde yer tutmaz.';

  @override
  String get modOffCountdownOldBody => 'Ayarları saatte kayıtlı ve hiçbir menüde değil, ama kronometre ve geri sayım işlemeye devam eder. Menüde yer tutmaz.';

  @override
  String get modOffFindBody => 'Kapalıyken geride kaldı uyarısı çalışmaz.';

  @override
  String get runStOffInline => 'Geri sayım yüzü kapalı: kronometre ve geri sayım başlatılamaz. Önce onu bir menüye ekle.';

  @override
  String get valueStopped => 'durdu';

  @override
  String get modStoppedTitle => 'Durdu.';

  @override
  String get modStoppedBody => 'Mod saatte çöktü ya da bozuldu; saat onu durdurdu, çalışmıyor. Yeniden başlatabilir ya da saatten kaldırabilirsin.';

  @override
  String get modStoppedMenuBody => 'Menüdeki yeri duruyor ve yere sayılıyor; menüde silik görünür.';

  @override
  String get actionRestart => 'Yeniden başlat';

  @override
  String get modFaultUid => 'Bu mod saatte zaten kurulu; liste yenilendi, yeniden deneyebilirsin.';

  @override
  String get modFaultStore => 'Saatin deposu bu modu alamadı (yer kalmamış ya da depo okunamıyor); başka bir modu saatten kaldırıp yeniden dene.';

  @override
  String get modFaultNoSlot => 'Saatte yeni bir mod için yer kalmadı; bir modu saatten kaldırıp yeniden dene.';

  @override
  String get modFaultUnverified => 'Saattekinin bu mod olduğu doğrulanamadı; güvenlik için anahtar gönderilmedi ve hiçbir şey silinmedi.';

  @override
  String get modLostTitle => 'Kayıpken.';

  @override
  String get modClockBody => 'Saat yüzü ana menünün ilk ekranıdır; yeri değişmez.';

  @override
  String get modKeepBody => 'Ana menüde sabit: kapatılamaz, ikinci menüye gidemez; telefon saatle buradan eşleşir.';

  @override
  String modLostBody(String after) {
    return 'Menüde durmaz; açıksa ve saat $after boyunca telefonuna ya da bilgisayarına bağlanamazsa kendiliğinden görünür.';
  }

  @override
  String get rowPlace => 'Yeri';

  @override
  String get rowModeSettings => 'Mod ayarları';

  @override
  String get actionRemoveFromWatch => 'Saatten kaldır';

  @override
  String get removeModeTitle => 'Modu\nkaldır?';

  @override
  String get removeModeBody => 'Mod saatten silinir. Modlar bölümünden yeniden yükleyebilirsin.';

  @override
  String get actionPickFile => 'Dosyadan yükle';

  @override
  String get updateRejectedBody => 'Saat bu yazılımı kabul etmedi. Saattekiler değişmedi.';

  @override
  String get updateFileBadBody => 'Bu dosyalar BLE91 yazılımı değil ya da bu saate uymuyor.';

  @override
  String get modeFind => 'Telefon - laptop';

  @override
  String get mode2fa => '2FA kodları';

  @override
  String get modeHttp => 'Telefondan istek';

  @override
  String get modeHa => 'Home Assistant';

  @override
  String get modeBall => 'Karar topu';

  @override
  String get findTitle => 'Telefonu\nbul.';

  @override
  String findBody(String chip) {
    return 'Saatte $chip yüzünde A\'ya bas: telefon, arama gelince çalan zil sesiyle hemen çalar; sessizdeyken de duyulur. Yeniden basınca susar.';
  }

  @override
  String get rowLeftBehind => 'Geride kaldı uyarısı';

  @override
  String get rowLeftBehindAfter => 'Uyarı (dk)';

  @override
  String findLeftBody(int minutes) {
    return 'Bağlantı $minutes dakika koparsa saat iki kez öter.';
  }

  @override
  String get ringTitle => 'Çalıyor.';

  @override
  String get ringBody => 'Saat telefonu arıyor. Bulunca sustur.';

  @override
  String get actionStopRing => 'Sustur';

  @override
  String get totpNoneTitle => 'Hesap\nyok.';

  @override
  String totpCountTitle(int count) {
    return '$count hesap.';
  }

  @override
  String get totpBody => 'Kodu saat kendisi hesaplar, telefon gerekmez. Anahtar saate yazılır, telefonda kalmaz.';

  @override
  String totpKeysBody(String chip) {
    return 'Saatte $chip yüzünde hesabın adı görünür. A sonraki hesaba geçer, L kodu gösterir, yine L adlara döner; kod açıkken A bir şey yapmaz. Kod yüzden çıkınca kapanır; M her zaman sonraki moda geçer.';
  }

  @override
  String get actionAddAccount => 'Hesap ekle';

  @override
  String get totpKeyTitle => 'Anahtar?';

  @override
  String get totpKeyHint => 'Sitenin 2FA ayarında verdiği anahtarı yapıştır.';

  @override
  String get a11yTotpKey => '2FA anahtarı';

  @override
  String get totpLabelTitle => 'Saatteki\nad?';

  @override
  String get totpLabelHint => 'Saatte hesabın adı olarak görünür: en çok 6 harf, rakam ya da tire.';

  @override
  String get a11yTotpLabel => 'Saatteki ad';

  @override
  String a11yTotpPreview(String name) {
    return 'Saatte: $name';
  }

  @override
  String totpNameOdd(String letters) {
    return 'Saatte farklı görünebilir: $letters. 1. ve 3. hanede üst ve alt çizgi birlikte yanar.';
  }

  @override
  String get totpAccountBody => 'Kod 30 saniyede bir değişir. Saat saatini telefondan aldığı için kod doğru kalır.';

  @override
  String get rowWatchName => 'Saatteki ad';

  @override
  String get rowAdded => 'Eklendi';

  @override
  String get actionDeleteFromWatch => 'Saatten sil';

  @override
  String get actionRenameOnWatch => 'Saatteki adı değiştir';

  @override
  String get totpRenameTitle => 'Yeni ad?';

  @override
  String get totpRenameHint => 'Yalnız saatte görünen ad değişir; anahtar saatte kalır. En çok 6 harf, rakam ya da tire.';

  @override
  String get totpDeleteTitle => 'Hesabı\nsil?';

  @override
  String get totpDeleteBody => 'Anahtar saatten silinir; telefonda kopyası yok. Yeniden eklemek için siteden yeni anahtar gerekir.';

  @override
  String get httpNoneTitle => 'Boş.';

  @override
  String httpCountTitle(int count) {
    return '$count istek.';
  }

  @override
  String httpBody(String chip) {
    return 'Saatte $chip yüzünde basılan tuş telefona gider; telefon isteği yapar, sonucu saate yazar. Telefon bağlı olmalı.';
  }

  @override
  String get keyA => 'A';

  @override
  String get keyALong => 'A uzun';

  @override
  String get keyL => 'L';

  @override
  String get keyLLong => 'L uzun';

  @override
  String get valueEmpty => 'boş';

  @override
  String get httpEditTitle => 'İstek?';

  @override
  String get httpEditHint => 'Adresi yaz. Saat sonucun ilk 6 harfini gösterir.';

  @override
  String get a11yHttpUrl => 'İstek adresi';

  @override
  String get rowMethod => 'Yöntem';

  @override
  String get rowOnWatch => 'Saatte';

  @override
  String get httpShowCode => 'Kod';

  @override
  String get httpShowReply => 'Yanıt';

  @override
  String get actionSave => 'Kaydet';

  @override
  String get actionClearButton => 'Tuşu boşalt';

  @override
  String get haReadyTitle => 'Hazır.';

  @override
  String get haNoKeyTitle => 'Anahtar\nyok.';

  @override
  String get haBody => 'Saat Home Assistant\'a telefonsuz yayın yapar: A ve L\'de tek, çift ve uzun basış. Home Assistant\'ta BTHome cihazı olarak eklenir.';

  @override
  String get rowDevice => 'Cihaz';

  @override
  String get rowKey => 'Anahtar';

  @override
  String get actionMakeKey => 'Anahtar üret';

  @override
  String get haKeyTitle => 'Anahtar.';

  @override
  String get haKeyBody => 'Home Assistant cihazı eklerken bu anahtarı sorar. Kimseyle paylaşma.';

  @override
  String get actionCopy => 'Kopyala';

  @override
  String get a11yCopied => 'Kopyalandı.';

  @override
  String get actionNewKey => 'Yeni anahtar üret';

  @override
  String get haNewTitle => 'Yeni\nanahtar?';

  @override
  String get haNewBody => 'Eski anahtar çalışmaz olur; Home Assistant\'ta yenisini girmen gerekir.';

  @override
  String get ballTitle => 'Sor.';

  @override
  String ballBody(String chip) {
    return 'Soruyu içinden sor, saatte $chip yüzünde A\'ya bas. Saat beş cevaptan birini gösterir.';
  }

  @override
  String get ballYes => 'evet';

  @override
  String get ballNo => 'hayır';

  @override
  String get ballHalf => 'yarı yarıya';

  @override
  String get ballSure => 'kesin';

  @override
  String get ballSoon => 'yakında';

  @override
  String get rowScreenTexts => 'Ekran yazıları';

  @override
  String get textsTitle => 'Ekran\nyazıları';

  @override
  String valueTexts(int count) {
    return '$count yazı';
  }

  @override
  String valueTextsChanged(int count) {
    return '$count değişti';
  }

  @override
  String get textChanged => 'değişti';

  @override
  String get groupDaysTr => 'Türkçe gün adları';

  @override
  String get groupDaysEn => 'İngilizce gün adları';

  @override
  String get groupDaysDe => 'Almanca gün adları';

  @override
  String get groupTopLeft => 'Sol üst';

  @override
  String get groupMainLine => 'Ana satır';

  @override
  String get groupBluetooth => 'Bluetooth';

  @override
  String get txtModeName => 'Mod adı';

  @override
  String get txtStopwatch => 'Kronometre';

  @override
  String get txtSleepOff => 'Uyku kapalı';

  @override
  String get txtSleepNight => 'Gece uykusu';

  @override
  String get txtSleepAlways => 'Hep uyku';

  @override
  String get txtDaysMark => 'Kalan gün işareti';

  @override
  String get txtDaysUnknown => 'Kalan gün bilinmiyor';

  @override
  String get txtSeconds => 'Saniye';

  @override
  String get txtMark => 'İşaret';

  @override
  String get txtPairOpen => 'Eşleşme açık';

  @override
  String get txtBtOn => 'Açıldı';

  @override
  String get txtBtOff => 'Kapandı';

  @override
  String get txtPairFail => 'Eşleşme olmadı';

  @override
  String get txtLost => 'Kayıp';

  @override
  String get txtMessage => 'Mesaj';

  @override
  String get txtPhoneLinked => 'Telefon bağlı';

  @override
  String get txtNoPhone => 'Telefon yok';

  @override
  String get txtRinging => 'Çalıyor';

  @override
  String get txtBluetoothOff => 'Bluetooth kapalı';

  @override
  String get txtAlertOn => 'Uyarı açık';

  @override
  String get txtAlertOff => 'Uyarı kapalı';

  @override
  String get txtNoAccounts => 'Hesap yok';

  @override
  String get txtTimeNotSet => 'Saat ayarlı değil';

  @override
  String get txtWaiting => 'Bekliyor';

  @override
  String get txtSent => 'Gönderildi';

  @override
  String get txtNoReply => 'Cevap yok';

  @override
  String get txtNoKey => 'Anahtar yok';

  @override
  String get txtReady => 'Hazır';

  @override
  String get txtNotSent => 'Gönderilemedi';

  @override
  String get txtYes => 'Evet';

  @override
  String get txtNo => 'Hayır';

  @override
  String get txtHalf => 'Yarı yarıya';

  @override
  String get txtSure => 'Kesin';

  @override
  String get txtSoon => 'Yakında';

  @override
  String get placeTopLeft => 'Sol üstteki iki hane';

  @override
  String get placeMainLine => 'Ana satırın altı hanesi';

  @override
  String placeMainOne(int digit) {
    return 'Ana satırın $digit. hanesi';
  }

  @override
  String placeMainTwo(int first, int second) {
    return 'Ana satırın $first. ve $second. hanesi';
  }

  @override
  String get editTextHint => 'Bir çizgiye dokun: yanar ya da söner.';

  @override
  String get tieMiddle => 'Ortadaki dikey çizgi iki parça görünür, tek teldir.';

  @override
  String get tieSecond => 'İkinci hanede sağdaki iki dikey çizgi tek teldir, soldaki ikisi de: ikişer ikişer yanarlar.';

  @override
  String tieTopBottomOne(int digit) {
    return '$digit. hanede üst ve alt çizgi tek teldir: biri yanarsa öteki de yanar.';
  }

  @override
  String tieTopBottomTwo(int first, int second) {
    return '$first. ve $second. hanede üst ve alt çizgi tek teldir: biri yanarsa öteki de yanar.';
  }

  @override
  String get rowStartFromLetters => 'Harfle başla';

  @override
  String get actionReset => 'Geri al';

  @override
  String get actionShowOnWatch => 'Saatte göster';

  @override
  String get statusShowingOnWatch => 'Saatte görünüyor';

  @override
  String get readCustom => 'özel';

  @override
  String get readBlank => 'boş';

  @override
  String get a11yPrevText => 'Önceki yazı';

  @override
  String get a11yNextText => 'Sonraki yazı';

  @override
  String a11yTextPlace(String place) {
    return 'Saatte yeri: $place';
  }

  @override
  String a11yDigit(int digit) {
    return '$digit. hane';
  }

  @override
  String a11yWire(int digit, String wire) {
    return '$digit. hane, $wire';
  }

  @override
  String get segTop => 'üst';

  @override
  String get segUpperRight => 'sağ üst';

  @override
  String get segLowerRight => 'sağ alt';

  @override
  String get segBottom => 'alt';

  @override
  String get segLowerLeft => 'sol alt';

  @override
  String get segUpperLeft => 'sol üst';

  @override
  String get segMiddle => 'orta';

  @override
  String get segMiddleVertical => 'orta dikey';

  @override
  String get segDot => 'nokta';

  @override
  String get segRightPair => 'sağdaki iki dikey';

  @override
  String get segLeftPair => 'soldaki iki dikey';

  @override
  String get segTopBottom => 'üst ve alt';

  @override
  String get segTopBottomMiddle => 'üst, alt ve orta';

  @override
  String get textsNoneFree => 'Saatte yer kalmadı: en çok 32 yazı düzeltilebilir.';

  @override
  String get rowMacLock => 'Mac kilidi';

  @override
  String get macLockTitle => 'Mac\'i\nkilitle.';

  @override
  String get macLockBody => 'Saat bu Mac\'e bağlıyken çalışır, pencere kapalıyken de. Yalnız kilitler; açmak için parolan gerekir.';

  @override
  String get macLockAwayBody => 'Saatle bağlantı koptuğu an kilitlenir, Mac\'i kullanıyor olsan bile. Sinyal gücüne bakmaz.';

  @override
  String get rowMacLockFind => 'Saatten kilitle';

  @override
  String get rowMacLockAway => 'Bağlantı kopunca kilitle';

  @override
  String get actionLockNow => 'Şimdi kilitle';

  @override
  String findBodyMac(String chip) {
    return 'Saatte $chip yüzünde A\'ya bas: Mac hemen kilitlenir.';
  }

  @override
  String findBodyMacOff(String chip) {
    return 'Saatten kilitle kapalı: saatte $chip yüzünde A\'ya basınca Mac bir şey yapmaz. Açmak için Ayarlar > Mac kilidi.';
  }

  @override
  String get alarmDaily => 'her gün';

  @override
  String get alarmWeekdays => 'hafta içi';

  @override
  String get alarmWeekend => 'hafta sonu';

  @override
  String get alarmOnce => 'tek sefer';

  @override
  String alarmsBody(String chip) {
    return '$chip işaretli alarm saatin tuşlarıyla da kurulur.';
  }

  @override
  String alarmNext(String day) {
    return 'Sıradaki alarm: $day.';
  }

  @override
  String get alarmEditBody => 'Hiç gün seçmezsen bir kez çalar.';

  @override
  String get alarmSnoozeBody => 'Çalarken sol üst tuş 5 dakika erteler, öbür tuşlar kapatır.';

  @override
  String get rowDays => 'Günler';

  @override
  String get rowTune => 'Ritim';

  @override
  String get tuneClassic => 'Klasik';

  @override
  String get tuneSlow => 'Yavaş';

  @override
  String get tuneFast => 'Hızlı';

  @override
  String get tuneRising => 'Artan';

  @override
  String get rowSnooze => 'Erteleme';

  @override
  String get actionPlayOnWatch => 'Saatte çal';

  @override
  String get actionAddAlarm => 'Alarm ekle';

  @override
  String get actionDeleteAlarm => 'Alarmı sil';

  @override
  String a11yAlarmOnOff(String time) {
    return 'Alarm $time';
  }

  @override
  String get optAuto => 'Otomatik';

  @override
  String get optManual => 'Elle';

  @override
  String get actionSetTime => 'Saati elle ayarla';

  @override
  String get timeManualTitle => 'Elle.';

  @override
  String get timeManualBody => 'Bağlantıda saat değiştirilmez. Gerçek saatten farklı kurarsan 2FA kodları geçersiz olur.';

  @override
  String timeSetBody(String date) {
    return '$date. Yazınca otomatik ayar kapanır.';
  }

  @override
  String get unitDay => 'Gün';

  @override
  String get unitMonth => 'Ay';

  @override
  String get unitYear => 'Yıl';

  @override
  String get rowStopwatch => 'Kronometre';

  @override
  String get rowPresets => 'Hazır (dk)';

  @override
  String get runStart => 'Başlat';

  @override
  String get runPause => 'Duraklat';

  @override
  String get runStop => 'Durdur';

  @override
  String get runReset => 'Sıfırla';

  @override
  String menuOffBody(String when) {
    return 'Saat bağlı değil (son okuma $when); sıralamak ve kaldırmak için yakına getir.';
  }

  @override
  String modesOffBody(String when) {
    return 'Saat bağlı değil (son okuma $when); mod yüklemek ya da yerini değiştirmek için yakına getir.';
  }

  @override
  String get ownerAdd => 'Sahiplik ekle';

  @override
  String get ownerEmptyTitle => 'Sahibi?';

  @override
  String get ownerFoundTitle => 'Sahibi\nvar.';

  @override
  String get ownerFieldName => 'Ad soyad';

  @override
  String get ownerFieldMail => 'E-posta';

  @override
  String get ownerFieldPhone => 'Telefon';

  @override
  String get ownerBody =>
      'Saatini kaybedersen bulan kişi sana ulaşabilsin diye. Yazdıkların saatte saklanır; BLE91 uygulamasıyla saate bağlanan herkes görür. Yalnız göstermek istediklerini yaz.';

  @override
  String get ownerClearBody => 'Silmek için alanı boşalt ve saate yaz.';

  @override
  String get ownerFoundBody => 'Bulduysan haber ver.';

  @override
  String get ownerMineAction => 'Bu saat benim';

  @override
  String get ownerBadChar => 'Saat bu alandaki bir karakteri kabul etmez (| ya da görünmez bir denetim veya yön karakteri); onu sil.';

  @override
  String get ownerFaultInvalid => 'Saat bir alanı kabul etmedi: geçersiz bir karakter var ya da çok uzun. Yazılmayan alanlar değişmedi.';

  @override
  String get ownerFaultStore => 'Saatte yer yok; kart yazılamadı. Yazılmayan alanlar değişmedi.';

  @override
  String a11yOwnerCard(String lines) {
    return 'Sahiplik, $lines. Düzenle';
  }

  @override
  String a11yOwnerCardOff(String lines) {
    return 'Sahiplik, $lines';
  }

  @override
  String get a11yOwnerFound => 'Saatin sahibi';

  @override
  String get importRow => 'Dosyadan mod ekle';

  @override
  String foreignModeFallback(int slot) {
    return 'Mod $slot';
  }

  @override
  String get modStarLegend => '* Başka yazarın modu.';

  @override
  String a11yForeignMode(String name) {
    return 'Dosyadan eklenen mod: $name';
  }

  @override
  String get valueNoAuthor => '--';

  @override
  String get authorKnown => 'Bu yazarın modunu daha önce kurdun.';

  @override
  String get authorNew => 'Yeni yazar. Parmak izini yazarın yayımladığıyla karşılaştır.';

  @override
  String get authorChanged => 'Dikkat: bu modun yazarı değişmiş.';

  @override
  String authorNameChanged(String oldName, String newName) {
    return 'Bu yazarın adı değişmiş: $oldName yerine $newName.';
  }

  @override
  String authorNameTaken(String name) {
    return 'Dikkat: $name adıyla daha önce başka bir parmak izi kurdun.';
  }

  @override
  String get importReservedName => 'Bu dosya BLE91 adını kullanıyor; kurulmaz.';

  @override
  String get importUpdateNote => 'Saattekinin yeni sürümü; ayarları korunur.';

  @override
  String get importWatchFpLabel => 'Saatte göreceğin parmak izi';

  @override
  String get importFullFpLabel => 'Tam parmak izi';

  @override
  String get rowSize => 'Boyutu';

  @override
  String valueKilobytes(String value) {
    return '$value KB';
  }

  @override
  String get importRejectTitle => 'Kabul\nedilmez.';

  @override
  String get importBadFile => 'Bu bir mod dosyası değil.';

  @override
  String get importBadDamaged => 'Dosya bozuk ya da değiştirilmiş.';

  @override
  String get importBadSize => 'Dosya bozuk ya da saate sığmayacak kadar büyük.';

  @override
  String get importBadApi => 'Bu mod, saatteki yazılım sürümüyle uyumlu değil.';

  @override
  String get importBadKey => 'Dosyanın yazar bilgisi geçersiz.';

  @override
  String get importBadUid => 'Bu dosya BLE91’in kendi modlarından birinin kimlik numarasını kullanıyor; güvenlik için kurulmaz.';

  @override
  String get importSameIdOther => 'Saatte aynı numarayı kullanan başka bir mod var. Önce onu kaldır.';

  @override
  String get importListBroken => 'Saatteki mod listesi bozuk görünüyor; güvenlik için kurulmaz. Bağlantıyı yenileyip yeniden dene.';

  @override
  String get importSameVersion => 'Saatte bu sürüm zaten kurulu.';

  @override
  String get importOldFw => 'Önce saat yazılımını güncelle.';

  @override
  String get importRefused => 'Saat bu modu kabul etmedi. Saattekiler değişmedi.';

  @override
  String get actionPickOtherFile => 'Başka dosya seç';

  @override
  String get importWaitTitle => 'Saatte\nonayla.';

  @override
  String get importWaitBody => 'Saatte parmak izini karşılaştır. Aynıysa A’ya bas, değilse L’ye bas.';

  @override
  String valueSecondsLeft(int seconds) {
    return '$seconds sn';
  }

  @override
  String a11yTimeLeft(int seconds) {
    return 'Kalan süre: $seconds saniye';
  }

  @override
  String get importNotInstalledTitle => 'Kurulmadı.';

  @override
  String get importCancelled => 'Saatte L’ye bastın ya da süre doldu. Saattekiler değişmedi.';

  @override
  String get importBusyTitle => 'Saat\nmeşgul.';

  @override
  String get importBusy => 'Saatte L\'ye bastığın için saat 1 dakika yeni mod kabul etmez. Bir dakika sonra yeniden dene.';

  @override
  String importBusySeconds(int seconds) {
    return 'Saatte L\'ye bastığın için saat 1 dakika yeni mod kabul etmez. Yaklaşık $seconds sn sonra yeniden dene.';
  }

  @override
  String get importBusyWaiting => 'Saatte başka bir mod onay bekliyor ya da kuruluyor. O bitince yeniden dene.';

  @override
  String get importLostTitle => 'Bağlantı\nkoptu.';

  @override
  String get importLostBody => 'Saatte A’ya basarsan mod yine kurulur. Basmazsan kurulmaz. Sonucu Modlar’da gör.';

  @override
  String get importLostEarlyBody => 'Mod kurulmadı. Yeniden bağlanınca tekrar dene.';

  @override
  String get importUpdated => 'Yeni sürüm kuruldu.';

  @override
  String get importUnplaced => 'Mod kuruldu ama menüye girmedi; şimdilik kapalı. Yeri’nden bir menü seç.';

  @override
  String get foreignBody => 'Uygulamada ayarı yok.';

  @override
  String get rowFingerprint => 'Parmak izi';

  @override
  String get foreignNoInfo19 => 'Adı ve parmak izi, saat yazılımı güncellenince görünür.';

  @override
  String get removeForeignBody => 'Mod saatten silinir. Yeniden kurmak için dosyası gerekir.';

  @override
  String get importOlder => 'Saatte bu modun daha yeni bir sürümü kurulu.';

  @override
  String get modSummaryClock => 'Gün, tarih ve saati saniyesiyle gösterir. Telefona bağlandığında saat kendiliğinden düzelir.';

  @override
  String get modSummaryAlarm => 'Uygulamadan altı alarma kadar kurarsın; günleri, ritmi ve ertelemesi ayrı. Saat başı çan da buradan açılır.';

  @override
  String get modSummaryCountdown => 'Kronometreyle süre ve tur tutarsın. Geri sayım, süre bitince öter ve ışığı yakar. İkisi başka yüzdeyken de sürer.';

  @override
  String get modSummarySleep =>
      'Pilin kaç gün kaldığını ve gerilimini gösterir. Pil tasarrufu için ekran uykusu buradan ayarlanır. L\'ye uzun basınca yeni telefon ya da bilgisayar eşleşmeye açılır (bL OPEn).';

  @override
  String get modSummaryLost => 'Saat 36 saat telefonuna ya da bilgisayarına bağlanamazsa yazdığın numarayı gösterir; bulan kişi seni arayabilir.';

  @override
  String get modSummaryFind => 'A\'ya basınca telefonun çalar, Mac\'te ise Mac kilitlenir. Telefonu geride bırakırsan saat öter; bu uyarıyı L uzun açar.';

  @override
  String get modSummary2fa => '2FA kodlarını saat kendisi üretir ve gösterir, en çok 6 hesap. Gizli anahtar yalnız saatte durur; telefon gerekmez.';

  @override
  String get modSummaryHttp => 'Bir tuşa basınca bağlı telefon ya da Mac bir web adresine istek gönderir, örneğin ışık yakar. Cevap saatte görünür.';

  @override
  String get modSummaryHa =>
      'Saatin tuşları ışıkları ve cihazları doğrudan Bluetooth\'la yönetir; şifreli sinyali Home Assistant ya da bir alıcı alır. Telefon gerekmez.';

  @override
  String get modSummaryBall => 'Soruyu içinden sor, A\'ya bas: saat beş cevaptan birini rastgele gösterir. Karar veremediğin anlar için bir oyun.';

  @override
  String get modNoAbout => 'Yazar bu mod için açıklama eklememiş.';

  @override
  String get rowAuthorName => 'Yazar adı';

  @override
  String get rowGithubName => 'GitHub adı';

  @override
  String get rowModVersion => 'Sürüm';

  @override
  String get authorNameNote => 'Ad yazarın kendi yazdığıdır; doğrulanmaz. Güvenilir olan parmak izidir.';

  @override
  String get authorGithubNote => 'Tam parmak izini yazarın GitHub sayfasındakiyle karşılaştır.';

  @override
  String authorNameChangedTaken(String oldName, String newName) {
    return 'Dikkat: bu yazar adını $oldName yerine $newName yapmış. Bu adla daha önce başka bir parmak izi kurdun.';
  }

  @override
  String get importManifestIgnored => 'Dosyadaki mod bilgisi okunamadı, yok sayıldı. Mod yine de kurulabilir.';

  @override
  String get rowSource => 'Geldiği yer';

  @override
  String get valueSourceFile => 'Dosya';

  @override
  String get valueSourceBundled => 'BLE91 güncellemesi';

  @override
  String get rowNewerVersion => 'Yeni sürümü var';

  @override
  String get modKeysTitle => 'Saatte ne yapar';

  @override
  String a11yBundledMode(String name) {
    return 'Uygulamayla gelen mod: $name';
  }

  @override
  String get foreignSettingsRow => 'Ayarları';

  @override
  String get foreignSettingsTitle => 'Ayarlar.';

  @override
  String get foreignSettingsNote => 'Bu ayarlar saatte açık durur ve yalnız bu moda gider.';

  @override
  String get foreignSettingsBusy => 'Saat şu an yazmıyor; birazdan yeniden denenecek.';

  @override
  String get foreignSettingsFull => 'Saatte bu modun yeri dolu; ayar yazılamadı.';

  @override
  String get foreignSettingsOld => 'Ayarlar için önce saat yazılımını güncelle.';

  @override
  String get modAboutRow => 'Mod hakkında';

  @override
  String get importSendTitle => 'Saate\ngönderiliyor';

  @override
  String get importSendBody => 'Henüz kurulmadı; saatte onaylayınca kurulur.';

  @override
  String get importSendBodyApproved => 'Saatte onayladın. Gönderim bitince mod kurulur.';

  @override
  String get importLostSentBody => 'Gönderim bitmişti; mod kurulmuş olabilir. Sonucu Modlar’da gör.';

  @override
  String get rowWatchLight => 'Saatin ışığı';

  @override
  String get lightTitle => 'Işık.';

  @override
  String get lightBody => 'L’ye basınca saatin ışığı bu sürede ve bu renkte yanar. Sürekli yanması için M basılıyken L’ye bas; aynı hareket söndürür.';

  @override
  String get rowLightDuration => 'Süre';

  @override
  String get rowLightColor => 'Renk';

  @override
  String valueLight(int seconds, String color) {
    return '$seconds sn, $color';
  }

  @override
  String get lightOld => 'Işık ayarı için önce saat yazılımını güncelle.';

  @override
  String get colorGreen => 'Yeşil';

  @override
  String get colorBlue => 'Mavi';

  @override
  String get colorRed => 'Kırmızı';

  @override
  String get colorYellow => 'Sarı';

  @override
  String get colorCyan => 'Turkuaz';

  @override
  String get colorPurple => 'Mor';

  @override
  String get colorWhite => 'Beyaz';

  @override
  String valueAppUpdate(String version) {
    return 'uygulama $version';
  }

  @override
  String get actionUpdateApp => 'Uygulamayı güncelle';

  @override
  String get statusChecking => 'Kontrol ediliyor';

  @override
  String get appCheckFail => 'Yeni sürüm bilgisi alınamadı. İnternet bağlantına bak.';

  @override
  String appUpdateBody(String size) {
    return 'Yeni uygulama GitHub\'dan iner ($size MB) ve kurulmadan önce doğrulanır. Yeni saat yazılımı varsa onun içindedir.';
  }

  @override
  String get appUpdateMacBody => 'Yeni sürümü indirme sayfasından indir, uygulamadan çık ve eskisinin yerine koy. Ayarların korunur.';

  @override
  String get appUpdateIosBody => 'iPhone sürümü bilgisayardan kurulur. Kaynak kodu bilgisayarda güncelle ve uygulamayı yeniden kur.';

  @override
  String get actionDownload => 'İndir';

  @override
  String get actionOpenDownloads => 'İndirme sayfasını aç';

  @override
  String get appDownTitle => 'İndiriliyor';

  @override
  String get appDownBody => 'Bitene kadar uygulama açık kalsın.';

  @override
  String get appInstTitle => 'İndirildi.';

  @override
  String get appInstBody =>
      'Android onayını ister. İlk seferde BLE91\'in uygulama kurmasına izin vermen gerekir. Kurulumda uygulama kapanır. Kendiliğinden açılmazsa sen aç. Ayarların korunur.';

  @override
  String get actionInstallApp => 'Uygulamayı kur';

  @override
  String get appFailNet => 'İndirme bitmedi. İnternet bağlantına bak ve yeniden dene.';

  @override
  String get appFailFile => 'İndirilen dosya doğrulanamadı ve silindi. Hiçbir şey kurulmadı.';

  @override
  String get appFailSpace => 'Telefonda yeterli yer yok. Yer aç ve yeniden dene.';

  @override
  String get appFailInstall => 'Android bu dosyayı kurmadı. Uygulaman değişmedi.';

  @override
  String get actionOpenStore => 'Play Store\'da aç';

  @override
  String get pairNoCopyTitle => 'Dönüş\nhazır değil.';

  @override
  String get pairNoCopyBody =>
      'Saat daha silinmedi. Ollee\'ye geri dönebilmek için önce Ollee uygulamasını bu telefona kur. BLE91 oradan bir kopya alır; uygulamayı açman gerekmez.';

  @override
  String get pairNoCopyFail => 'Saat daha silinmedi. Ollee uygulaması okunamadı, bu yüzden dönüş kopyası alınamadı.';

  @override
  String pairNoCopyOther(String chip) {
    return 'Saat daha silinmedi. Ollee uygulamasındaki yazılım, BLE91\'in tanıdığından farklı bir sürüm; kopya alınamadı. Kurarsan geri dönüş BLE91 ile değil, saat $chip yazarken Ollee uygulamasıyla yapılır.';
  }

  @override
  String get pairNoCopyGoOn => 'Kopyasız devam et';

  @override
  String get pairCopyReady => 'Ollee\'ye geri dönüş kopyası hazır.';

  @override
  String get pairCopyNone => 'Geri dönüş kopyası yok.';

  @override
  String get pairCopyOtherDevice => 'Bu cihazdan Ollee\'ye geri dönülemez. Bunun için Android telefon ve Ollee uygulaması gerekir.';
}

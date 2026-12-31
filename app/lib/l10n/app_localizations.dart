import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('de'), Locale('en'), Locale('tr')];

  /// Alt sekme. Saat = cihaz.
  ///
  /// In tr, this message translates to:
  /// **'Saat'**
  String get tabWatch;

  /// Orta sekmenin adı ve o sekmenin başlığı. Sekmenin adı Yüzler'dir; içindeki her ekrana mod denir.
  ///
  /// In tr, this message translates to:
  /// **'Yüzler'**
  String get tabFaces;

  /// Alt sekme ve Ayarlar ekranının başlığı.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar'**
  String get tabSettings;

  /// İki parçalı seçimde seçenek.
  ///
  /// In tr, this message translates to:
  /// **'Açık'**
  String get commonOn;

  /// İki parçalı seçimde seçenek.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı'**
  String get commonOff;

  /// Satır değeri, cümle içi küçük harf.
  ///
  /// In tr, this message translates to:
  /// **'açık'**
  String get valueOn;

  /// Satır değeri, cümle içi küçük harf.
  ///
  /// In tr, this message translates to:
  /// **'kapalı'**
  String get valueOff;

  /// Vazgeçme eylemi: ilk açılışta ikincil bağlantı, saati unutma onayında düğme.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get commonCancel;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Devam et'**
  String get commonContinue;

  /// Düğme: saati yeniden arar.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden ara'**
  String get actionSearchAgain;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden dene'**
  String get actionRetry;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Baştan dene'**
  String get actionStartOver;

  /// Düğme: ayarı saate gönderir.
  ///
  /// In tr, this message translates to:
  /// **'Saate yaz'**
  String get actionWriteToWatch;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Yazılımı yükle'**
  String get actionInstallSoftware;

  /// Düğme: telefonun ayarlarını açar.
  ///
  /// In tr, this message translates to:
  /// **'Ayarları aç'**
  String get actionOpenSettings;

  /// Düğmenin yerine geçen durum; sonunda kare imleç yanıp söner, nokta yok.
  ///
  /// In tr, this message translates to:
  /// **'Yazılıyor'**
  String get statusWriting;

  /// Satır değeri ve cümle içi; küçük harf.
  ///
  /// In tr, this message translates to:
  /// **'bugün {time}'**
  String valueToday(String time);

  /// Satır değeri ve cümle içi; küçük harf.
  ///
  /// In tr, this message translates to:
  /// **'dün {time}'**
  String valueYesterday(String time);

  /// Süre.
  ///
  /// In tr, this message translates to:
  /// **'{days} gün'**
  String valueDays(int days);

  /// Pil satırının değeri. percent dile göre biçimlenmiş gelir (%100 / 100%).
  ///
  /// In tr, this message translates to:
  /// **'{percent}, {days} gün'**
  String valueBattery(String percent, int days);

  /// Birim çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'{value} mV'**
  String valueMillivolts(String value);

  /// Birim çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'{value} µA'**
  String valueMicroamps(String value);

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'yok'**
  String get valueNone;

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'çalışıyor'**
  String get valueWorking;

  /// Başlık; sonunda kare imleç yanıp söner, nokta yok. Satır başına en çok 9 harf.
  ///
  /// In tr, this message translates to:
  /// **'Aranıyor'**
  String get searchTitle;

  /// Başlık. Satır başına en çok 8 harf.
  ///
  /// In tr, this message translates to:
  /// **'Saat\nyok.'**
  String get lostTitle;

  /// Ekran okuyucu: LAP yanıyor.
  ///
  /// In tr, this message translates to:
  /// **'Saat bağlı'**
  String get a11yWatchConnected;

  /// Ekran okuyucu: LAP sönük.
  ///
  /// In tr, this message translates to:
  /// **'Saat bağlı değil'**
  String get a11yWatchNotConnected;

  /// Ekran okuyucu: − düğmesi.
  ///
  /// In tr, this message translates to:
  /// **'{label}: azalt'**
  String a11yDecrease(String label);

  /// Ekran okuyucu: + düğmesi.
  ///
  /// In tr, this message translates to:
  /// **'{label}: artır'**
  String a11yIncrease(String label);

  /// Ekran okuyucu duyurusu.
  ///
  /// In tr, this message translates to:
  /// **'Saate yazıldı.'**
  String get a11ySaved;

  /// Ekran okuyucu: sekme çubuğunun adı.
  ///
  /// In tr, this message translates to:
  /// **'Bölümler'**
  String get a11yTabs;

  /// Başlık; sonunda kare imleç, nokta yok. Satır başına en çok 9 harf.
  ///
  /// In tr, this message translates to:
  /// **'Saatini\nbağla'**
  String get pairIdleTitle;

  /// Tek cümle.
  ///
  /// In tr, this message translates to:
  /// **'Saati doğru tut, pili gör, yazılımı güncelle. Hesap gerekmez.'**
  String get pairIdleBody;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Saati ara'**
  String get pairIdleAction;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'İzin\nkapalı.'**
  String get pairDeniedTitle;

  /// No description provided for @pairDeniedBody.
  ///
  /// In tr, this message translates to:
  /// **'Saati bulmak için Bluetooth izni gerekiyor.'**
  String get pairDeniedBody;

  /// Başlık; ad olduğu için nokta yok.
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth'**
  String get btOffTitle;

  /// Başlıktaki 'Bluetooth' sözünü tamamlar.
  ///
  /// In tr, this message translates to:
  /// **'Telefonunda Bluetooth kapalı. Açınca arama kendiliğinden başlar.'**
  String get pairBtOffBody;

  /// No description provided for @pairSearchBody.
  ///
  /// In tr, this message translates to:
  /// **'Saati telefonun yanına getir.'**
  String get pairSearchBody;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Bulundu.'**
  String get pairFoundTitle;

  /// Bulunan saatin yakınlığı.
  ///
  /// In tr, this message translates to:
  /// **'hemen yanında'**
  String get deviceNear;

  /// Bulunan saatin yakınlığı.
  ///
  /// In tr, this message translates to:
  /// **'biraz uzakta'**
  String get deviceFar;

  /// Başlık: birden çok saat bulundu.
  ///
  /// In tr, this message translates to:
  /// **'Hangisi?'**
  String get pairPickTitle;

  /// Başlık. 00 saatin ekranındaki yüz adıdır, değişmez.
  ///
  /// In tr, this message translates to:
  /// **'00’a\ngeç.'**
  String get pairAllow1Title;

  /// No description provided for @pairAllow1Body.
  ///
  /// In tr, this message translates to:
  /// **'Saatin sol alt tuşuna, ekranda {chip} görünene kadar bas.'**
  String pairAllow1Body(String chip);

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'00 göründü'**
  String get pairAllow1Action;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Basılı\ntut.'**
  String get pairAllow2Title;

  /// No description provided for @pairAllow2Body.
  ///
  /// In tr, this message translates to:
  /// **'Sol üst tuşu 2 saniye tut. Ekranda {chip} yazar.'**
  String pairAllow2Body(String chip);

  /// Düğme. bL OPEn saatin ekranındaki yazıdır, değişmez.
  ///
  /// In tr, this message translates to:
  /// **'bL OPEn yazdı'**
  String get pairAllow2Action;

  /// İkincil bağlantı.
  ///
  /// In tr, this message translates to:
  /// **'bL OPEn yazmıyor'**
  String get pairAllow2NoWindow;

  /// Başlık: saatteki kodu uygulamaya yazma.
  ///
  /// In tr, this message translates to:
  /// **'Kodu\nyaz.'**
  String get pairCodeTitle;

  /// Kod saatte görünür, kullanıcı uygulamaya yazar; uygulama kodu hiçbir zaman göstermez.
  ///
  /// In tr, this message translates to:
  /// **'Saatte 6 haneli bir kod göründü. Aynısını buraya yaz. Uygulama kodu göstermez, yalnız denetler.'**
  String get pairCodeBody;

  /// Kod alanının adı (ekran okuyucu).
  ///
  /// In tr, this message translates to:
  /// **'Saatteki 6 haneli kod'**
  String get pairEnterCodeHint;

  /// Düğme: yazılan kodu denetle.
  ///
  /// In tr, this message translates to:
  /// **'Onayla'**
  String get pairConfirmAction;

  /// Başlık; sonunda kare imleç, nokta yok.
  ///
  /// In tr, this message translates to:
  /// **'Bağlanıyor'**
  String get pairConnectTitle;

  /// No description provided for @pairConnectBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat kodu hazırlıyor. Saati yakında tut.'**
  String get pairConnectBody;

  /// Başlık: saatte eşleşme penceresi açık değil.
  ///
  /// In tr, this message translates to:
  /// **'Pencere\nkapalı.'**
  String get pairWindowTitle;

  /// No description provided for @pairWindowHint.
  ///
  /// In tr, this message translates to:
  /// **'Saatte 00 yüzünde L’ye uzun bas. Ekranda {chip} yazınca kod gelir.'**
  String pairWindowHint(String chip);

  /// Başlık: kod tuttu, saatte A'ya basılmalı.
  ///
  /// In tr, this message translates to:
  /// **'Doğru.\nA’ya bas.'**
  String get pairPressAOnWatch;

  /// No description provided for @pairPressABody.
  ///
  /// In tr, this message translates to:
  /// **'Saatin sağındaki A tuşuna bas. Eşleşince saatte 2 saniye {chip} yazar.'**
  String pairPressABody(String chip);

  /// Başlık: yazılan kod saattekiyle aynı değil.
  ///
  /// In tr, this message translates to:
  /// **'Kod\ntutmadı.'**
  String get pairCodeWrongTitle;

  /// Tek hak: yanlış kodda uygulama bağlantıyı keser, saat pencereyi kendisi kapatır.
  ///
  /// In tr, this message translates to:
  /// **'Deneme bitti: uygulama bağlantıyı kesti, saat de pencereyi kapattı. Kapanmadıysa saatte M’ye bas. Yeniden denemek için L’ye yeniden uzun bas.'**
  String get pairCodeWrongBody;

  /// Düğme: eşleşmeyi baştan dene.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden dene'**
  String get pairRetryAction;

  /// Başlık: eşleşme kod sorulamadan ya da onaylanamadan bitti.
  ///
  /// In tr, this message translates to:
  /// **'Olmadı.'**
  String get pairAbortTitle;

  /// Kod gösterilemeyen her hatada.
  ///
  /// In tr, this message translates to:
  /// **'Saatte M’ye bas, saatteki kodu onaylama.'**
  String get pairAbortBody;

  /// No description provided for @pairWhyWindow.
  ///
  /// In tr, this message translates to:
  /// **'Saatte pencere 2 dakika içinde açılmadı.'**
  String get pairWhyWindow;

  /// No description provided for @pairWhyPress.
  ///
  /// In tr, this message translates to:
  /// **'A’ya 1 dakika içinde basılmadı.'**
  String get pairWhyPress;

  /// No description provided for @pairWhyRejected.
  ///
  /// In tr, this message translates to:
  /// **'Saat denemeyi kabul etmedi ya da cevabı tutmadı.'**
  String get pairWhyRejected;

  /// No description provided for @pairWhyConnection.
  ///
  /// In tr, this message translates to:
  /// **'Saatle bağlantı kurulamadı ya da koptu.'**
  String get pairWhyConnection;

  /// No description provided for @pairWhyStore.
  ///
  /// In tr, this message translates to:
  /// **'Eşleşme bu cihaza kaydedilemedi, ama saat kaydetmiş olabilir. Saatteki kayıtları silmek istersen 00 yüzünde A’ya uzun bas, {chip} sorulunca A ile onayla; saat bütün cihazları unutur.'**
  String pairWhyStore(String chip);

  /// İkincil bağlantı: saat hiç cevap vermediyse.
  ///
  /// In tr, this message translates to:
  /// **'Saatte eski yazılım olabilir'**
  String get pairMaybeOldKernel;

  /// Başlık: saatteki BLE91 yazılımı yeni eşleşmeyi bilmiyor.
  ///
  /// In tr, this message translates to:
  /// **'Eski\nyazılım.'**
  String get pairOldTitle;

  /// No description provided for @pairOldBody.
  ///
  /// In tr, this message translates to:
  /// **'Saatteki yazılım bu uygulamadan eski, yeni eşleşmeyi bilmiyor. Saatte L ile A’yı birlikte 5 saniye basılı tut; ekranda {chip} yazınca yazılımı buradan yükle.'**
  String pairOldBody(String chip);

  /// Düğme. bOOt saatin ekranındaki yazıdır, değişmez.
  ///
  /// In tr, this message translates to:
  /// **'bOOt yazdı'**
  String get pairOldAction;

  /// Başlık: eşleşme bitti, bağlantı yeniden kuruluyor.
  ///
  /// In tr, this message translates to:
  /// **'Eşleşti.'**
  String get pairPairedTitle;

  /// No description provided for @pairPairedBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat bu cihazı tanıdı. Bağlantı yeniden kuruluyor; birkaç saniye sürebilir.'**
  String get pairPairedBody;

  /// Başlık: saat bu cihazı tanımıyor.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden\neşleştir.'**
  String get pairUnknownTitle;

  /// No description provided for @pairUnknownBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat sıfırlanmış ya da bu cihazı unutmuş. Yeniden eşleştir.'**
  String get pairUnknownBody;

  /// Oturum el sıkışmasında anahtar tutmadı.
  ///
  /// In tr, this message translates to:
  /// **'Saat bu cihazın anahtarını doğrulamadı: iki taraftaki kayıtlar uyuşmuyor. Yeniden eşleştir.'**
  String get pairAuthFailBody;

  /// Düğme: eşleşme ekranını açar.
  ///
  /// In tr, this message translates to:
  /// **'Eşleştir'**
  String get pairAgainAction;

  /// Başlık: bulunan BLE91 saati eşleşilen saat değil.
  ///
  /// In tr, this message translates to:
  /// **'Başka\nsaat.'**
  String get otherWatchTitle;

  /// No description provided for @otherWatchBody.
  ///
  /// In tr, this message translates to:
  /// **'Bulunan BLE91 saati bu cihazın eşleştiği saat değil. Kendi saatini yakına getir. Bu saati kullanmak için önce Ayarlar’da saati unut.'**
  String get otherWatchBody;

  /// macOS CBError 14; yalnız Ollee yazılımlı saatte (ilk kurulum) gösterilir.
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz saatle eski bir Bluetooth eşleşmesini hatırlıyor, saat ise silmiş (kod {code}). Cihazın Bluetooth ayarlarında saati unut, sonra yeniden dene.'**
  String bleFaultPeerRemoved(int code);

  /// No description provided for @bleFaultTimeout.
  ///
  /// In tr, this message translates to:
  /// **'Saat zamanında cevap vermedi (kod {code}). Saati yakına getir.'**
  String bleFaultTimeout(int code);

  /// Şifreleme ya da kimlik doğrulama hatası; yalnız Ollee yazılımlı saatte (ilk kurulum) gösterilir.
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth şifrelemesi kurulamadı (kod {code}). Cihaz saatin eski eşleşmesini hatırlıyor olabilir; Bluetooth ayarlarında saati unut.'**
  String bleFaultAuth(int code);

  /// BLE91 yolunda kimlik doğrulama ya da eski eşleşme hatası (macOS CBError 14/15, Android HCI 5/6). İşletim sisteminin Bluetooth ayarlarında unut öğüdü verilmez.
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth bağlantıyı reddetti (kod {code}). Bluetooth’u kapatıp aç, sonra yeniden dene.'**
  String bleFaultRefused(int code);

  /// No description provided for @bleFaultOther.
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth bağlantıyı kurmadı (kod {code}).'**
  String bleFaultOther(int code);

  /// Başlık; sonunda kare imleç, nokta yok.
  ///
  /// In tr, this message translates to:
  /// **'Son\nadım'**
  String get pairSyncTitle;

  /// No description provided for @pairSyncBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat ayarlanıyor, pil okunuyor.'**
  String get pairSyncBody;

  /// Başlık: ilk bağlama bitti.
  ///
  /// In tr, this message translates to:
  /// **'Bağlandı.'**
  String get pairDoneTitle;

  /// percent dile göre biçimlenmiş gelir.
  ///
  /// In tr, this message translates to:
  /// **'Saat ayarlandı. Pil {percent}, yaklaşık {days} gün gider.'**
  String pairDoneBody(String percent, int days);

  /// Pil okunamadıysa.
  ///
  /// In tr, this message translates to:
  /// **'Saat ayarlandı.'**
  String get pairDoneBodyNoBattery;

  /// No description provided for @pairLostBody.
  ///
  /// In tr, this message translates to:
  /// **'Saatin camına parmağınla 3 kez tıklat. {chip} yazınca yeniden ara.'**
  String pairLostBody(String chip);

  /// İkincil bağlantı.
  ///
  /// In tr, this message translates to:
  /// **'Başka cihaza bağlı olabilir'**
  String get pairLostMaybeBusy;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Saat\nmeşgul.'**
  String get pairBusyTitle;

  /// No description provided for @pairBusyBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat aynı anda tek cihaza bağlanır. Öbür cihazda Bluetooth’u kapat.'**
  String get pairBusyBody;

  /// Başlık. 00 değişmez.
  ///
  /// In tr, this message translates to:
  /// **'Önce\n00.'**
  String get pairNoWindowTitle;

  /// No description provided for @pairNoWindowBody.
  ///
  /// In tr, this message translates to:
  /// **'Sol alt tuş her basışta ekranı değiştirir. {chip} gelince dur, sol üst tuşu basılı tut.'**
  String pairNoWindowBody(String chip);

  /// İkincil bağlantı. bOOt değişmez.
  ///
  /// In tr, this message translates to:
  /// **'Ekranda bOOt yazıyor'**
  String get pairNoWindowBoot;

  /// No description provided for @pairBootBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat yazılım bekliyor. Bağlamadan, buradan yükleyebilirsin.'**
  String get pairBootBody;

  /// No description provided for @pairStockTitle.
  ///
  /// In tr, this message translates to:
  /// **'Ollee\nyazılımı.'**
  String get pairStockTitle;

  /// No description provided for @pairStockBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu saatte Ollee\'nin kendi yazılımı var. BLE91\'in yazılımı kurulabilir. Önce saatin kartına bakılır; şimdilik saatte bir şey değişmez.'**
  String get pairStockBody;

  /// No description provided for @pairStockAction.
  ///
  /// In tr, this message translates to:
  /// **'Kartı denetle'**
  String get pairStockAction;

  /// No description provided for @pairStockCheckTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bakılıyor.'**
  String get pairStockCheckTitle;

  /// No description provided for @pairStockCheckBody.
  ///
  /// In tr, this message translates to:
  /// **'Saatin kart sürümü okunuyor. Saati telefonun yanında tut.'**
  String get pairStockCheckBody;

  /// No description provided for @pairStockConfirmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Silinsin\nmi?'**
  String get pairStockConfirmTitle;

  /// board: kart sürümü, ör. 01.05.00.
  ///
  /// In tr, this message translates to:
  /// **'Kart {board}: BLE91 kurulabilir. Saatteki Ollee yazılımı ve bütün ayarlar silinir.'**
  String pairStockConfirmBody(String board);

  /// No description provided for @pairStockConfirmAction.
  ///
  /// In tr, this message translates to:
  /// **'Sil ve kur'**
  String get pairStockConfirmAction;

  /// No description provided for @pairStockWrongTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu kart\nolmaz.'**
  String get pairStockWrongTitle;

  /// board: saatin kartı; supported: denenmiş kart.
  ///
  /// In tr, this message translates to:
  /// **'Kartın sürümü {board}. BLE91 yalnız {supported} kartında denendi. Saate hiçbir şey yüklenmedi.'**
  String pairStockWrongBody(String board, String supported);

  /// No description provided for @pairStockInstallTitle.
  ///
  /// In tr, this message translates to:
  /// **'Kuruluyor.'**
  String get pairStockInstallTitle;

  /// percent dile göre biçimlenmiş gelir.
  ///
  /// In tr, this message translates to:
  /// **'Yüklenen: {percent}. Saati telefonun yanında tut, uygulamayı kapatma.'**
  String pairStockInstallBody(String percent);

  /// No description provided for @pairStockFailTitle.
  ///
  /// In tr, this message translates to:
  /// **'Olmadı.'**
  String get pairStockFailTitle;

  /// No description provided for @pairStockFailBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat değişmedi. Başka bir telefona bağlı olmadığına bak, sonra yeniden dene.'**
  String get pairStockFailBody;

  /// Ekran okuyucu: adım göstergesi.
  ///
  /// In tr, this message translates to:
  /// **'Adım {step}/4: {name}'**
  String a11yStepNow(int step, String name);

  /// Adım adı.
  ///
  /// In tr, this message translates to:
  /// **'saati ara'**
  String get a11yStepFind;

  /// Adım adı.
  ///
  /// In tr, this message translates to:
  /// **'saati hazırla'**
  String get a11yStepPrepare;

  /// Adım adı.
  ///
  /// In tr, this message translates to:
  /// **'kodu gir'**
  String get a11yStepCode;

  /// Adım adı.
  ///
  /// In tr, this message translates to:
  /// **'saati ayarla'**
  String get a11yStepSet;

  /// No description provided for @a11yStepsAllDone.
  ///
  /// In tr, this message translates to:
  /// **'Dört adım da tamam.'**
  String get a11yStepsAllDone;

  /// No description provided for @a11yStepsDone.
  ///
  /// In tr, this message translates to:
  /// **'4 adımdan {done} tamam.'**
  String a11yStepsDone(int done);

  /// No description provided for @a11yStepsNone.
  ///
  /// In tr, this message translates to:
  /// **'Henüz başlanmadı.'**
  String get a11yStepsNone;

  /// Ana ekran başlığı: saat bağlı.
  ///
  /// In tr, this message translates to:
  /// **'Bağlı.'**
  String get homeConnectedTitle;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Saat ayarı'**
  String get rowTimeSync;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Pil'**
  String get rowBattery;

  /// Satır adı, yüz adı ve geri bağlantısı (saatin WA yüzü).
  ///
  /// In tr, this message translates to:
  /// **'Kayıp ekranı'**
  String get rowLostScreen;

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'numara yok'**
  String get valueNoNumber;

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'numara kayıtlı'**
  String get valueNumberSaved;

  /// Düğme; en çok 26 harf.
  ///
  /// In tr, this message translates to:
  /// **'Kayıp ekranına numara yaz'**
  String get homeAddNumberAction;

  /// Düğme. Sürüm numarasına ek getirilmez (ek sayıya göre değişir).
  ///
  /// In tr, this message translates to:
  /// **'{version} sürümünü yükle'**
  String actionInstallVersion(String version);

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Pil\naz.'**
  String get homeLowTitle;

  /// No description provided for @homeLowBody.
  ///
  /// In tr, this message translates to:
  /// **'{days, plural, =0{Bir günden az kaldı.} other{Yaklaşık {days} gün kaldı.}} Saate CR2016 pil takılır.'**
  String homeLowBody(int days);

  /// No description provided for @homeSearchBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat yakındaysa birkaç saniyede bağlanır.'**
  String get homeSearchBody;

  /// Başlık: saat bağlı değil (uzakta ya da Bluetooth'u kapalı).
  ///
  /// In tr, this message translates to:
  /// **'Bağlı\ndeğil.'**
  String get homeOffTitle;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Son bağlantı'**
  String get rowLastConnection;

  /// Satır adı: saat bağlı değilken.
  ///
  /// In tr, this message translates to:
  /// **'Son okunan pil'**
  String get rowBatteryLastRead;

  /// Satır adı; yardım ekranına götürür.
  ///
  /// In tr, this message translates to:
  /// **'Bağlanmıyor mu?'**
  String get rowNotConnecting;

  /// No description provided for @homeHelpBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat yanındaysa camına 3 kez tıklat. {chip} yazınca yeniden ara. 5 tıklatma Bluetooth’u kapatır.'**
  String homeHelpBody(String chip);

  /// Başlıktaki 'Bluetooth' sözünü tamamlar.
  ///
  /// In tr, this message translates to:
  /// **'Telefonunda Bluetooth kapalı. Açınca saat kendiliğinden bağlanır.'**
  String get homeBtOffBody;

  /// No description provided for @homeBootBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat yazılım bekliyor. Son sürüm telefonda hazır.'**
  String get homeBootBody;

  /// Başlık: saat telefonun saatine ayarlı.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlı.'**
  String get syncTitle;

  /// when: valueToday ya da valueYesterday.
  ///
  /// In tr, this message translates to:
  /// **'Saat her bağlantıda telefonun saatine ayarlanır. Son ayar {when}.'**
  String syncBody(String when);

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Şimdi ayarla'**
  String get syncAction;

  /// Başlık kalan gün sayısıdır (valueDays).
  ///
  /// In tr, this message translates to:
  /// **'Tahmindir. Kalan gün, son 4 günün ortalama harcamasından hesaplanır; ilk pil bitince saat hesabını düzeltir.'**
  String get batteryBody;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Doluluk'**
  String get rowCharge;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Gerilim'**
  String get rowVoltage;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Ortalama tüketim'**
  String get rowAverageDraw;

  /// Başlık: yazılım güncel.
  ///
  /// In tr, this message translates to:
  /// **'Saat güncel.'**
  String get upToDateTitle;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Son kontrol'**
  String get rowLastCheck;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden kontrol et'**
  String get actionCheckAgain;

  /// Başlık: çökme yok, bütün parçalar çalışıyor.
  ///
  /// In tr, this message translates to:
  /// **'Sağlam.'**
  String get aboutWatchOkTitle;

  /// Başlık: çökme var ya da bir parça çalışmıyor.
  ///
  /// In tr, this message translates to:
  /// **'Arızalı.'**
  String get aboutWatchBadTitle;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Kart sürümü'**
  String get rowBoard;

  /// Satır adı (saat kristali).
  ///
  /// In tr, this message translates to:
  /// **'Kristal'**
  String get rowCrystal;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Çökme'**
  String get rowCrashes;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Bellek'**
  String get rowStorage;

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'{bytes} bayt dolu'**
  String valueBytesUsed(int bytes);

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Cama tıklatma'**
  String get rowKnock;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'{version}\nhazır.'**
  String updateReadyTitle(String version);

  /// Yeni sürümün yüklenmesinden önceki uyarı. Sürüm notu ayrı bir paragraftır, bu cümleye eklenmez.
  ///
  /// In tr, this message translates to:
  /// **'Yüklerken saat 2 dakika kullanılamaz; ayarların kalır.'**
  String get updateReadyBody;

  /// Başlık; sonunda kare imleç, nokta yok. En çok 10 harf.
  ///
  /// In tr, this message translates to:
  /// **'Yükleniyor'**
  String get updateRunTitle;

  /// No description provided for @updateRunBody.
  ///
  /// In tr, this message translates to:
  /// **'Saati telefonun yanında tut. Bitene kadar saatte {chip} yazar.'**
  String updateRunBody(String chip);

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Yüklendi.'**
  String get updateDoneTitle;

  /// No description provided for @updateDoneBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat {version} ile açıldı. Ayarların yerinde.'**
  String updateDoneBody(String version);

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Yarıda\nkaldı.'**
  String get updateFailTitle;

  /// No description provided for @updateFailBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat bozulmadı; {chip} ekranında bekliyor. Telefonun yanına getir, yazılım baştan yüklenir.'**
  String updateFailBody(String chip);

  /// No description provided for @restoreHalfwayBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat bozulmadı; {chip} ekranında bekliyor. Telefonun yanına getir, Ollee\'nin yazılımı baştan yüklenir.'**
  String restoreHalfwayBody(String chip);

  /// Düğme: yarıda kalan dönüşü bitirir.
  ///
  /// In tr, this message translates to:
  /// **'Ollee yazılımını yükle'**
  String get restoreHalfwayAction;

  /// Satır: dönmek yerine BLE91 yüklenir.
  ///
  /// In tr, this message translates to:
  /// **'BLE91\'i yükle'**
  String get restoreHalfwayBle91;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden yükle'**
  String get actionInstallAgain;

  /// Ana menü listesinin üstündeki cümle: saatte bu sırayla gezilir.
  ///
  /// In tr, this message translates to:
  /// **'Saatte sol alt tuşa kısa basınca bu sırayla gezilir.'**
  String get facesBody;

  /// Yüz adı (saat yüzü).
  ///
  /// In tr, this message translates to:
  /// **'Saat'**
  String get faceClock;

  /// Yüz adı, satır adı ve geri bağlantısı.
  ///
  /// In tr, this message translates to:
  /// **'Alarm'**
  String get faceAlarm;

  /// Yüz adı.
  ///
  /// In tr, this message translates to:
  /// **'Geri sayım'**
  String get faceCountdown;

  /// Yüz adı ve satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Ekran uykusu'**
  String get faceSleep;

  /// 00 modunun listedeki adı (kullanıcı kararı 24 Aralık 2026: her dilde Info). faceSleep modun içindeki ayarın adı olarak kalır.
  ///
  /// In tr, this message translates to:
  /// **'Info'**
  String get faceInfo;

  /// Seçenek ve başlık.
  ///
  /// In tr, this message translates to:
  /// **'24 saat'**
  String get format24;

  /// Seçenek ve başlık.
  ///
  /// In tr, this message translates to:
  /// **'12 saat'**
  String get format12;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Biçim'**
  String get rowFormat;

  /// Seçenek.
  ///
  /// In tr, this message translates to:
  /// **'Türkçe'**
  String get langTurkish;

  /// Seçenek.
  ///
  /// In tr, this message translates to:
  /// **'İngilizce'**
  String get langEnglish;

  /// Seçenek: saatteki gün adlarının dili Almanca (SO MO dI …). Saat yazılımı 0.2.0-dev6 ve üstündeyse görünür.
  ///
  /// In tr, this message translates to:
  /// **'Almanca'**
  String get langGerman;

  /// Başlık: alarm kapalı.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı.'**
  String get alarmOffTitle;

  /// Satır adı: alarm kapalıyken saatini de gösterir.
  ///
  /// In tr, this message translates to:
  /// **'Alarm, {time}'**
  String rowAlarmWithTime(String time);

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Saat başı sinyali'**
  String get rowChime;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Alarm saatini değiştir'**
  String get actionChangeAlarmTime;

  /// Ekran okuyucu: düzenleyicinin adı.
  ///
  /// In tr, this message translates to:
  /// **'Alarm saati'**
  String get a11yAlarmTime;

  /// Ekran okuyucu: düzenleyicinin adı.
  ///
  /// In tr, this message translates to:
  /// **'Geri sayım süresi'**
  String get a11yCountdownTime;

  /// Artır-azalt satırının adı. Saat = 60 dakika.
  ///
  /// In tr, this message translates to:
  /// **'Saat'**
  String get unitHour;

  /// Artır-azalt satırının adı.
  ///
  /// In tr, this message translates to:
  /// **'Dakika'**
  String get unitMinute;

  /// Artır-azalt satırının adı.
  ///
  /// In tr, this message translates to:
  /// **'Saniye'**
  String get unitSecond;

  /// No description provided for @countdownBody.
  ///
  /// In tr, this message translates to:
  /// **'Geri sayımın süresi. Kronometrenin ayarı yok.'**
  String get countdownBody;

  /// Seçenek.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı'**
  String get sleepOff;

  /// Seçenek: 23–7 arası.
  ///
  /// In tr, this message translates to:
  /// **'Gece'**
  String get sleepNight;

  /// Seçenek.
  ///
  /// In tr, this message translates to:
  /// **'Hep'**
  String get sleepAlways;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı.'**
  String get sleepOffTitle;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Gece.'**
  String get sleepNightTitle;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Hep.'**
  String get sleepAlwaysTitle;

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'kapalı'**
  String get valueSleepOff;

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'gece'**
  String get valueSleepNight;

  /// Satır değeri.
  ///
  /// In tr, this message translates to:
  /// **'hep'**
  String get valueSleepAlways;

  /// No description provided for @sleepOffBody.
  ///
  /// In tr, this message translates to:
  /// **'Ekran hiç kapanmaz.'**
  String get sleepOffBody;

  /// No description provided for @sleepNightBody.
  ///
  /// In tr, this message translates to:
  /// **'23:00 ile 07:00 arasında, tuşa basılmayınca ekran kapanır.'**
  String get sleepNightBody;

  /// No description provided for @sleepAlwaysBody.
  ///
  /// In tr, this message translates to:
  /// **'Tuşa basılmayınca ekran gece gündüz kapanır.'**
  String get sleepAlwaysBody;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Süre (sn)'**
  String get rowSleepDelay;

  /// Seçim satırının altında tek cümle.
  ///
  /// In tr, this message translates to:
  /// **'Yazılamadı. Saat cevap vermedi.'**
  String get writeFailedInline;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Numara\nyok.'**
  String get lostNoneTitle;

  /// Kayıp ekranı sayfası: ne zaman devreye girdiği. after: bağlantısız geçmesi gereken süre (lostAfter36h ya da lostAfter5d; saatin sürümüne göre).
  ///
  /// In tr, this message translates to:
  /// **'Açıkken: saat {after} boyunca telefonuna ya da bilgisayarına bağlanamazsa kayıp ekranı kendiliğinden açılır ve bu numarayı gösterir. Yeniden bağlanınca kapanır. Saatin Bluetooth\'unu kapattığın süre sayılmaz; saat yeniden başlarsa (pil değişimi, güncelleme) {after} baştan sayılır.'**
  String lostBody(String after);

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Numara yaz'**
  String get actionAddNumber;

  /// Başlık: numara kayıtlı.
  ///
  /// In tr, this message translates to:
  /// **'Kayıtlı.'**
  String get lostSavedTitle;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Numara'**
  String get rowNumber;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Numarayı değiştir'**
  String get actionChangeNumber;

  /// Başlık: numara girilir.
  ///
  /// In tr, this message translates to:
  /// **'Numara?'**
  String get numberTitle;

  /// No description provided for @numberHint.
  ///
  /// In tr, this message translates to:
  /// **'Yalnız rakam, + ve boşluk.'**
  String get numberHint;

  /// Ekran okuyucu: yazı alanının adı.
  ///
  /// In tr, this message translates to:
  /// **'Kayıp ekranı numarası'**
  String get a11yLostNumber;

  /// when: valueToday ya da valueYesterday.
  ///
  /// In tr, this message translates to:
  /// **'Saat bağlı değil. Son okuma {when}.'**
  String offBody(String when);

  /// Başlık: ayar yazılamadı.
  ///
  /// In tr, this message translates to:
  /// **'Olmadı.'**
  String get writeFailTitle;

  /// No description provided for @writeFailBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat cevap vermedi. Ayar değişmedi.'**
  String get writeFailBody;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Yazılım\neski.'**
  String get oldFwTitle;

  /// No description provided for @oldFwBody.
  ///
  /// In tr, this message translates to:
  /// **'Saatteki yazılım bu ayarı telefondan almıyor. Saatte tuşlarla değiştir ya da yazılımı güncelle.'**
  String get oldFwBody;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Yazılımı güncelle'**
  String get actionUpdateSoftware;

  /// Satır adı; en çok 22 harf.
  ///
  /// In tr, this message translates to:
  /// **'Arka planda bağlı kal'**
  String get rowBackground;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Güncelleme kontrolü'**
  String get rowUpdateCheck;

  /// Satır adı ve geri bağlantısı.
  ///
  /// In tr, this message translates to:
  /// **'Bildirimler'**
  String get rowNotifications;

  /// Satır değeri: açık bildirim sayısı.
  ///
  /// In tr, this message translates to:
  /// **'{count} açık'**
  String valueCountOn(int count);

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama hakkında'**
  String get rowAboutApp;

  /// Uygulama hakkında: geliştirici satırı; değer kişi adı (Emek Ulaş), çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'Geliştirici'**
  String get rowDeveloper;

  /// Uygulama hakkında: web sitesi satırı (remaker.ch/ble91). Kullanıcı kararı: altyapıda hazır, şimdilik gizli (ayarlar.dart'ta yorum satırı).
  ///
  /// In tr, this message translates to:
  /// **'Web sitesi'**
  String get rowWebsite;

  /// Uygulama hakkında: GitHub satırı; değer kaynak kodunun adresi (github.com/reporemaker/BLE91), düz yazı.
  ///
  /// In tr, this message translates to:
  /// **'GitHub'**
  String get rowGithub;

  /// Saati unutma: Ayarlar'da satır, onay ekranında altı çizili bağlantı.
  ///
  /// In tr, this message translates to:
  /// **'Saati unut'**
  String get actionForgetWatch;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'{count} açık.'**
  String notifCountTitle(int count);

  /// Başlık: hiçbir bildirim açık değil.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı.'**
  String get notifNoneTitle;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Pil az'**
  String get notifLow;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Yeni yazılım'**
  String get notifNew;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Saat kayıp'**
  String get notifLost;

  /// Satır değeri: güncelleme kontrolü kapalıyken.
  ///
  /// In tr, this message translates to:
  /// **'güncelleme kontrolü kapalı'**
  String get valueCheckOff;

  /// Başlık: resmi uygulama değil.
  ///
  /// In tr, this message translates to:
  /// **'BLE91.'**
  String get aboutAppTitle;

  /// No description provided for @aboutAppBody.
  ///
  /// In tr, this message translates to:
  /// **'BLE91, F-91W\'nin içindeki Ollee Watch One kartı için yazılmış saat yazılımı ve uygulamasıdır. Çekirdek, açık kaynak ollee-mip (MIT) üzerine kuruldu. Hesap, sunucu ve izleme yok. Yeni sürüm için günde bir kez GitHub\'a bakar; Ayarlar, Bağlantı\'da kapatılır. Teşekkürler: kart için Gregor Simeonov\'a (Ollee), çekirdeğin temeli için ollee-mip\'e (Gyle Bugaoan).'**
  String get aboutAppBody;

  /// Satır adı.
  ///
  /// In tr, this message translates to:
  /// **'Saat yazılımının lisansı'**
  String get rowFirmwareLicence;

  /// Satır adı: Uygulama hakkında sayfasında bağlantı günlüğünü açar.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı günlüğü'**
  String get rowLinkLog;

  /// Ayarlar > Uygulama hakkında: açık kaynak lisans sayfasını açan satır
  ///
  /// In tr, this message translates to:
  /// **'Açık kaynak lisansları'**
  String get rowLicences;

  /// Başlık: bağlantı günlüğü sayfası.
  ///
  /// In tr, this message translates to:
  /// **'Günlük.'**
  String get linkLogTitle;

  /// Bağlantı günlüğü sayfasının açıklaması. Günlük satırları uygulamada gösterilmez; dosya gönderilir.
  ///
  /// In tr, this message translates to:
  /// **'Saatle bağlantının olayları bu cihazda bir dosyaya yazılır. Bir sorun olursa dosyayı gönder. Kod ve anahtar yazılmaz.'**
  String get linkLogBody;

  /// Bağlantı günlüğü boşken.
  ///
  /// In tr, this message translates to:
  /// **'Henüz kayıt yok.'**
  String get linkLogEmpty;

  /// Düğme (Android): bağlantı günlüğünü paylaşır.
  ///
  /// In tr, this message translates to:
  /// **'Paylaş'**
  String get actionShare;

  /// Satır (macOS): günlük dosyasını Finder'da seçili gösterir.
  ///
  /// In tr, this message translates to:
  /// **'Finder’da göster'**
  String get actionShowInFinder;

  /// Başlık.
  ///
  /// In tr, this message translates to:
  /// **'Saati\nunut?'**
  String get forgetTitle;

  /// Saati unut onayı: önce saatteki kayıt silinir, sonra bu cihazdaki.
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz saati unutur, saat de bu cihazın kaydını siler. Saatteki ayarlar kalır; yeniden bağlamak için eşleşme baştan yapılır.'**
  String get forgetBody;

  /// Başlık: saate ulaşılamadı, saat bu cihazın kaydını tutuyor.
  ///
  /// In tr, this message translates to:
  /// **'Saat\nbiliyor.'**
  String get forgetNoteTitle;

  /// No description provided for @forgetNoteBody.
  ///
  /// In tr, this message translates to:
  /// **'Saate ulaşılamadı: saat bu cihazın kaydını tutmaya devam ediyor. Silmek istersen saatte 00 yüzünde A’ya uzun bas, {chip} sorulunca A ile onayla; saat bütün cihazları unutur. Devam edince bu cihaz saati unutur.'**
  String forgetNoteBody(String chip);

  /// Düğme yazısı: saat ve cihaz kaydı siliniyor.
  ///
  /// In tr, this message translates to:
  /// **'Siliniyor'**
  String get forgetBusy;

  /// No description provided for @a11yBackEdit.
  ///
  /// In tr, this message translates to:
  /// **'düzenleme'**
  String get a11yBackEdit;

  /// No description provided for @restoreRow.
  ///
  /// In tr, this message translates to:
  /// **'Resmi Ollee yazılımına dön'**
  String get restoreRow;

  /// No description provided for @restoreTitle.
  ///
  /// In tr, this message translates to:
  /// **'Resmi yazılıma dönülsün mü?'**
  String get restoreTitle;

  /// No description provided for @restoreBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat Ollee\'nin kendi yazılımına döner. BLE91, modlar ve saatteki bütün ayarlar silinir; bu uygulama saate bir daha bağlanamaz. BLE91\'e geri dönmek için saati bu uygulamayla yeniden kurabilirsin.'**
  String get restoreBody;

  /// No description provided for @restoreNeedFile.
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazdan geri dönülemez. Android telefona BLE91\'i ve Ollee uygulamasını kur, saati orada eşleştir ve bu sayfayı aç.'**
  String get restoreNeedFile;

  /// No description provided for @restoreFileRow.
  ///
  /// In tr, this message translates to:
  /// **'Dönüş dosyası'**
  String get restoreFileRow;

  /// No description provided for @restoreReady.
  ///
  /// In tr, this message translates to:
  /// **'Hazır'**
  String get restoreReady;

  /// No description provided for @restoreMissing.
  ///
  /// In tr, this message translates to:
  /// **'Seç'**
  String get restoreMissing;

  /// No description provided for @restoreAction.
  ///
  /// In tr, this message translates to:
  /// **'Resmi yazılıma dön'**
  String get restoreAction;

  /// No description provided for @restoreDoneTitle.
  ///
  /// In tr, this message translates to:
  /// **'Saat resmi yazılımda'**
  String get restoreDoneTitle;

  /// No description provided for @restoreDoneBody.
  ///
  /// In tr, this message translates to:
  /// **'Ollee\'nin yazılımı yüklendi. Devam edince bu uygulama saati unutur; saati Ollee\'nin uygulamasıyla kullanabilirsin.'**
  String get restoreDoneBody;

  /// No description provided for @restoreFileBad.
  ///
  /// In tr, this message translates to:
  /// **'Bu bir dönüş dosyası değil ya da bu saatin kartı için değil.'**
  String get restoreFileBad;

  /// No description provided for @restoreOlleeRow.
  ///
  /// In tr, this message translates to:
  /// **'Ollee uygulamasından al'**
  String get restoreOlleeRow;

  /// No description provided for @restoreOlleeBusy.
  ///
  /// In tr, this message translates to:
  /// **'Okunuyor'**
  String get restoreOlleeBusy;

  /// No description provided for @restoreNeedOllee.
  ///
  /// In tr, this message translates to:
  /// **'Bunun için Ollee\'nin yazılımı gerekir. BLE91 onu bu telefondaki Ollee uygulamasından alır ve bir kopyasını saklar.'**
  String get restoreNeedOllee;

  /// No description provided for @restoreOlleeNoApp.
  ///
  /// In tr, this message translates to:
  /// **'Telefonda Ollee uygulaması yok. Play Store\'dan kur, sonra yeniden dene. Uygulamayı açman gerekmez.'**
  String get restoreOlleeNoApp;

  /// No description provided for @restoreOlleeNoMatch.
  ///
  /// In tr, this message translates to:
  /// **'Ollee uygulamasındaki sürüm farklı. BLE91\'i güncelle. Olmazsa saatte L ve A\'yı 5 saniye tut; {chip} yazınca Ollee uygulamasından yükle.'**
  String restoreOlleeNoMatch(String chip);

  /// No description provided for @restoreOlleeFail.
  ///
  /// In tr, this message translates to:
  /// **'Ollee uygulaması okunamadı. Yeniden dene.'**
  String get restoreOlleeFail;

  /// No description provided for @rowWatchSoftware.
  ///
  /// In tr, this message translates to:
  /// **'Saat yazılımı'**
  String get rowWatchSoftware;

  /// No description provided for @rowInApp.
  ///
  /// In tr, this message translates to:
  /// **'Telefonda hazır'**
  String get rowInApp;

  /// No description provided for @rowAppVersion.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama sürümü'**
  String get rowAppVersion;

  /// Satır adı (Sürümler, güncelleme varken). Değeri: GitHub'daki yayının sürüm numarası.
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürüm'**
  String get rowNewVersion;

  /// No description provided for @rowVersions.
  ///
  /// In tr, this message translates to:
  /// **'Sürümler'**
  String get rowVersions;

  /// No description provided for @rowUpdateAvailable.
  ///
  /// In tr, this message translates to:
  /// **'Güncelleme var'**
  String get rowUpdateAvailable;

  /// No description provided for @valueWatchUpdate.
  ///
  /// In tr, this message translates to:
  /// **'saat {version}'**
  String valueWatchUpdate(String version);

  /// No description provided for @updateAvailableTitle.
  ///
  /// In tr, this message translates to:
  /// **'Güncelleme var.'**
  String get updateAvailableTitle;

  /// No description provided for @valueUpdateAvailable.
  ///
  /// In tr, this message translates to:
  /// **'güncelleme var'**
  String get valueUpdateAvailable;

  /// Ekran okuyucu: geri bağlantısı. target: dönülecek ekranın adı.
  ///
  /// In tr, this message translates to:
  /// **'Geri: {target}'**
  String a11yBack(String target);

  /// Bugünden ve dünden eski okuma zamanı. date ve time o dilin biçiminde verilir.
  ///
  /// In tr, this message translates to:
  /// **'{date}, {time}'**
  String valueDateTime(String date, String time);

  /// Yüzler sekmesindeki üçlü seçim: saatin ana menüsü (sol alt tuşa kısa basış).
  ///
  /// In tr, this message translates to:
  /// **'Ana menü'**
  String get menuMain;

  /// Yüzler sekmesindeki üçlü seçim: saatin ikinci menüsü (sol alt tuşu basılı tutunca açılır).
  ///
  /// In tr, this message translates to:
  /// **'İkinci menü'**
  String get menuSecond;

  /// Ekran okuyucu: Ana menü / İkinci menü / Modlar seçiminin adı.
  ///
  /// In tr, this message translates to:
  /// **'Saatin menüleri'**
  String get a11yMenus;

  /// İkinci menüde hiç mod yokken. Ekleme yolu listenin altındaki menuAddHint cümlesinde.
  ///
  /// In tr, this message translates to:
  /// **'İkinci menü boş.'**
  String get menu2EmptyBody;

  /// İkinci menüde mod varken listenin üstündeki cümle.
  ///
  /// In tr, this message translates to:
  /// **'Saatte sol alt tuşu basılı tutunca açılır.'**
  String get menu2Body;

  /// Geri düğmesinin yazısı. Her sayfada aynıdır; dönülecek ekranın adı ekran okuyucuya a11yBack ile söylenir.
  ///
  /// In tr, this message translates to:
  /// **'Geri'**
  String get commonBack;

  /// Ayarlar: uygulamanın renk teması satırı.
  ///
  /// In tr, this message translates to:
  /// **'Tema'**
  String get rowTheme;

  /// Tema seçeneği: açık zemin.
  ///
  /// In tr, this message translates to:
  /// **'Açık'**
  String get themeLight;

  /// Tema seçeneği: koyu zemin (renkler ters döner).
  ///
  /// In tr, this message translates to:
  /// **'Koyu'**
  String get themeDark;

  /// Ayarlar: uygulamanın dili satırı; dil listesini açar. Değeri seçili dilin kendi adı (Deutsch, English, Türkçe) ya da "Telefonun dili". Saat yüzündeki gün adı dili ayrı bir ayardır; onunla birleştirilmez.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama dili'**
  String get rowLanguage;

  /// Dil listesi: telefonun dilini izleyen seçenek. Sağında o anki telefon dilinin kendi adı durur. Ayarlar satırında da değer olarak görünür.
  ///
  /// In tr, this message translates to:
  /// **'Telefonun dili'**
  String get langSystem;

  /// Dil ekranı başlığı: telefonun dili seçiliyken (iki satır). Bir dil seçiliyse başlık o dilin kendi adıdır ("Deutsch.").
  ///
  /// In tr, this message translates to:
  /// **'Telefonla\naynı.'**
  String get langSystemTitle;

  /// Dil ekranı: uygulamanın dili saatteki gün adlarını değiştirmez.
  ///
  /// In tr, this message translates to:
  /// **'Saatin dili de bu dil olur, gün adları dahil. Türkçe, İngilizce ve Almanca dışındaki dillerde İngilizce kullanılır.'**
  String get languageBody;

  /// Ayarlar: bağlantı ayarlarına giden satır.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı'**
  String get rowConnection;

  /// Bağlantı satırının değeri: arka planda bağlı kalma açık.
  ///
  /// In tr, this message translates to:
  /// **'arka planda'**
  String get valueBackgroundOn;

  /// Bağlantı satırının değeri: arka planda bağlı kalma kapalı.
  ///
  /// In tr, this message translates to:
  /// **'yalnız açıkken'**
  String get valueBackgroundOff;

  /// Bağlantı ekranı başlığı: uygulama kapalıyken de bağlı kalır (iki satır).
  ///
  /// In tr, this message translates to:
  /// **'Hep\nbağlı.'**
  String get connBgTitle;

  /// Bağlantı ekranı başlığı: yalnız uygulama açıkken bağlanır (iki satır).
  ///
  /// In tr, this message translates to:
  /// **'Açıkken\nbağlı.'**
  String get connFgTitle;

  /// Arka planda bağlı kalma açıkken.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama kapalıyken de saate bağlanır ve saati ayarlar.'**
  String get connBgBody;

  /// Arka planda bağlı kalma kapalıyken.
  ///
  /// In tr, this message translates to:
  /// **'Saat yalnız uygulama açıkken bağlanır.'**
  String get connFgBody;

  /// Yüzler sekmesindeki üçlü seçimin üçüncü parçası: saatteki bütün modların listesi.
  ///
  /// In tr, this message translates to:
  /// **'Modlar'**
  String get menuModes;

  /// Ekran okuyucu: menü sayfasındaki doluluk (ekranda 4/5 yazar). used: dolu yer, max: en çok yer.
  ///
  /// In tr, this message translates to:
  /// **'{max} yerden {used} tanesi dolu'**
  String a11yMenuFill(int used, int max);

  /// Ana menünün sonundaki SET satırının değeri: yeri değişmez, kaldırılamaz.
  ///
  /// In tr, this message translates to:
  /// **'sabit'**
  String get valueFixed;

  /// Kayıp ekranı satırının işareti: ana menünün 5 yerine sayılmaz, fazladan bir satır.
  ///
  /// In tr, this message translates to:
  /// **'+1'**
  String get menuPlusOne;

  /// Ekran okuyucu: SET ve kayıp ekranı satırına eklenir.
  ///
  /// In tr, this message translates to:
  /// **'menü yerlerinden sayılmaz'**
  String get a11yOutsideSlots;

  /// Modlar listesinde durum: mod saatte yok.
  ///
  /// In tr, this message translates to:
  /// **'yüklü değil'**
  String get valueNotInstalled;

  /// Modlar listesinin üstündeki cümle. Her moda dokununca modun sayfası açılır; yeri orada seçilir.
  ///
  /// In tr, this message translates to:
  /// **'Saatteki ve saate eklenebilecek bütün modlar. Birine dokun, yerini seç.'**
  String get modesBody;

  /// Saatte olmayan modun sayfasının başlığı (Modlar'dan açılır).
  ///
  /// In tr, this message translates to:
  /// **'Saatte\nyok.'**
  String get modNotInstalledTitle;

  /// Saatte olmayan modun sayfası: Yer seçiminde Ana ya da İkinci seçilince mod saate eklenir (yükleme ve yerleştirme tek işlem) ve menünün sonuna girer.
  ///
  /// In tr, this message translates to:
  /// **'Bir menü seç: mod saate eklenir ve o menünün sonuna girer.'**
  String get modInstallBody;

  /// Saatte olmayan ya da kapalı modun sayfasında, Yer seçiminin altında: iki menüde de yer yok, Ana ve İkinci basılmaz.
  ///
  /// In tr, this message translates to:
  /// **'İki menü de dolu. Önce bir modu menüden çıkar.'**
  String get modBothFull;

  /// Modun sayfasında, Yer seçiminin altında: o menü dolu, parçası baştan basılmaz. menu: Ana menü ya da İkinci menü; used/max: dolu yer ve en çok yer.
  ///
  /// In tr, this message translates to:
  /// **'{menu} dolu ({used}/{max}). Önce bir modu menüden çıkar.'**
  String menuFullNamed(String menu, int used, int max);

  /// Ana ve ikinci menü sayfasının ilk paragrafı: menünün doluluğu (Saat ve 00 sayılır; SET ve kayıp ekranı sayılmaz). Ekran okuyucuya a11yMenuFill ile okunur. menu: Ana menü ya da İkinci menü; used: dolu yer, max: en çok yer.
  ///
  /// In tr, this message translates to:
  /// **'{menu} {used}/{max}'**
  String menuFill(String menu, int used, int max);

  /// Menü sayfasında, listenin altında; yalnız menüde yer varken. Düz cümle, dokunulmaz.
  ///
  /// In tr, this message translates to:
  /// **'Mod eklemek için Modlar’a git.'**
  String get menuAddHint;

  /// Mod eklendikten sonra açılan sayfanın (ayar sayfası ya da modun sayfası) üstündeki kısa onay satırı.
  ///
  /// In tr, this message translates to:
  /// **'Ana menüye eklendi.'**
  String get addedToMain;

  /// Mod eklendikten sonra açılan sayfanın (ayar sayfası ya da modun sayfası) üstündeki kısa onay satırı.
  ///
  /// In tr, this message translates to:
  /// **'İkinci menüye eklendi.'**
  String get addedToSecond;

  /// Mod eklenirken (gerekirse saate yüklenir, sonra menüye girer) modun sayfasının altındaki bekleme durumu.
  ///
  /// In tr, this message translates to:
  /// **'Ekleniyor'**
  String get statusAdding;

  /// "Olmadı" sayfası: mod saate yüklendi ama menüye yazılamadı (kapalı kaldı). Yeniden denemede yükleme atlanır.
  ///
  /// In tr, this message translates to:
  /// **'Mod saatte ama menüye girmedi; şimdilik kapalı. Yeniden denersen yalnız menüye eklenir.'**
  String get addPlaceFailBody;

  /// Ekran uykusu (00) eski yerleşimde ikinci menüdeyse modun sayfasında.
  ///
  /// In tr, this message translates to:
  /// **'Saat bunu eski yerleşimden ikinci menüde tutuyor. Sonraki yazmada ana menüye geçer.'**
  String get mod00MoveBody;

  /// Kayıp ekranı sayfasının başlığı: kayıp ekranı kapalı.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı.'**
  String get lostOffTitle;

  /// Kayıp ekranı kapalıyken açıklama.
  ///
  /// In tr, this message translates to:
  /// **'Kapalıyken saat kayıp ekranını hiç açmaz.'**
  String get lostOffBody;

  /// Kayıp ekranında numara yokken.
  ///
  /// In tr, this message translates to:
  /// **'Numara girilene kadar kayıp ekranı açık olsa bile devreye girmez.'**
  String get lostNeedNumberBody;

  /// Eski çekirdekte (anahtarı bilmeyen) kayıp ekranı sayfasında.
  ///
  /// In tr, this message translates to:
  /// **'Bu saat yazılımında kayıp ekranı hep açık; kapatmak için saatin yazılımını güncelle.'**
  String get lostAlwaysOnBody;

  /// Kayıp ekranı süresi, lostBody ve modLostBody içinde: çekirdek 0.2.0-dev19 ve sonrası (ya da sürüm bilinmiyorsa).
  ///
  /// In tr, this message translates to:
  /// **'36 saat'**
  String get lostAfter36h;

  /// Kayıp ekranı süresi, lostBody ve modLostBody içinde: çekirdek 0.2.0-dev18 ve öncesi.
  ///
  /// In tr, this message translates to:
  /// **'5 gün'**
  String get lostAfter5d;

  /// Ana menüdeki kayıp ekranı satırının değeri: açık mı kapalı mı saatten henüz okunmadı (saat bağlı).
  ///
  /// In tr, this message translates to:
  /// **'okunuyor'**
  String get valueLostReading;

  /// Kayıp ekranının açık mı kapalı mı olduğu bilinmiyor (saat hiç okunmadı, şimdi bağlı değil).
  ///
  /// In tr, this message translates to:
  /// **'bilinmiyor'**
  String get valueLostUnknown;

  /// "Olmadı" sayfası: numara ilk kez yazıldı ama kayıp ekranını açma komutunu saat onaylamadı.
  ///
  /// In tr, this message translates to:
  /// **'Numara saate yazıldı ama kayıp ekranı açılamadı; kapalı olabilir. Kayıp ekranı sayfasında Açık’a bas.'**
  String get lostOnFailBody;

  /// "Olmadı" sayfası: 2F hesabı eklenemedi çünkü 2F modu hiçbir menüde değil ya da saat onu durdurmuş. Çözümü söyler.
  ///
  /// In tr, this message translates to:
  /// **'2FA kodları saatte kapalı ya da durmuş, bu yüzden hesap eklenmedi. Kapalıysa 2FA kodlarının sayfasında Yeri’nden bir menü seç; durmuşsa aynı sayfada yeniden başlat. Sonra yeniden dene.'**
  String get totpOffFailBody;

  /// Adı bilinmeyen bir modun satır adı (taslakta yer tutucu). Mod: saatin menülerinde duran ekran.
  ///
  /// In tr, this message translates to:
  /// **'Mod'**
  String get menuMode;

  /// Ekran okuyucu: sıralamada yukarı ok.
  ///
  /// In tr, this message translates to:
  /// **'Yukarı taşı: {label}'**
  String a11yMoveUp(String label);

  /// Ekran okuyucu: sıralamada aşağı ok.
  ///
  /// In tr, this message translates to:
  /// **'Aşağı taşı: {label}'**
  String a11yMoveDown(String label);

  /// Ekran okuyucu: sıralamada satır taşınınca yeni yeri.
  ///
  /// In tr, this message translates to:
  /// **'{label}, {position}. sıra'**
  String a11yPosition(String label, int position);

  /// Ana ve ikinci menü listesinin paragrafının sonu (en az iki sıralanabilir satır varsa): satırın başındaki üç çizgili tutamaçla sıralama.
  ///
  /// In tr, this message translates to:
  /// **'Sırayı değiştirmek için satırın başındaki çizgileri basılı tutup sürükle.'**
  String get menuEditHint;

  /// Modun kendi sayfasındaki satır: modu menüden çıkarır (kapalı). Mod, Modlar listesinden yeniden eklenir.
  ///
  /// In tr, this message translates to:
  /// **'Menüden kaldır'**
  String get actionRemoveFromMenu;

  /// Ekran okuyucu: menü satırının sonundaki çarpı düğmesi ve satırın 'menüden kaldır' eylemi.
  ///
  /// In tr, this message translates to:
  /// **'Menüden kaldır: {label}'**
  String a11yRemoveFromMenu(String label);

  /// Ekran okuyucu: menü satırının başındaki sürükleme tutamacı (üç çizgi).
  ///
  /// In tr, this message translates to:
  /// **'Sürükleyerek taşı: {label}'**
  String a11yDragHandle(String label);

  /// Ekran okuyucu duyurusu: mod menüden çıkarıldı ve saat onayladı.
  ///
  /// In tr, this message translates to:
  /// **'Menüden kaldırıldı: {label}'**
  String a11yRemovedFromMenu(String label);

  /// Ekran okuyucu: bir satırın yeni değeri (örnek: Uygulama dili: Türkçe).
  ///
  /// In tr, this message translates to:
  /// **'{label}: {value}'**
  String a11yRowValue(String label, String value);

  /// Modlar listesinde satır değeri: mod ana menüde.
  ///
  /// In tr, this message translates to:
  /// **'ana menü'**
  String get valueInMain;

  /// Modlar listesinde satır değeri: mod ikinci menüde.
  ///
  /// In tr, this message translates to:
  /// **'ikinci menü'**
  String get valueInSecond;

  /// Modlar listesinde satır değeri: ekran yalnız saat kayıpken görünür.
  ///
  /// In tr, this message translates to:
  /// **'kayıpken'**
  String get valueWhenLost;

  /// Modun yeri ekranının başlığı: mod ana menüde (iki satır).
  ///
  /// In tr, this message translates to:
  /// **'Ana\nmenüde.'**
  String get modMainTitle;

  /// Modun yeri ekranının başlığı: mod ikinci menüde (iki satır).
  ///
  /// In tr, this message translates to:
  /// **'İkinci\nmenüde.'**
  String get modSecondTitle;

  /// Modun yeri ekranının başlığı: mod hiçbir menüde değil.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı.'**
  String get modOffTitle;

  /// Kapalı modülün sayfası: saatte yüklü, menüde değil.
  ///
  /// In tr, this message translates to:
  /// **'Saatte yüklü ve ayarları kayıtlı, ama hiçbir menüde değil; çalışmaz ve menüde yer tutmaz. Bir menüye eklediğinde kaldığı yerden çalışır.'**
  String get modOffBody;

  /// Kapalı AL'nin sayfası (çekirdek dev18 ve üstü: kapalı AL susar).
  ///
  /// In tr, this message translates to:
  /// **'Ayarları saatte kayıtlı, ama hiçbir menüde değil; alarmlar ve saat başı çan çalmaz, saatteki simgeleri de söner. Alarm saatleri kayıtlı kalır; bir menüye eklediğinde yine çalarlar. Menüde yer tutmaz.'**
  String get modOffAlarmBody;

  /// Kapalı AL'nin sayfası, eski çekirdek (dev17 ve öncesi): menüde olmasa da alarm çalar.
  ///
  /// In tr, this message translates to:
  /// **'Ayarları saatte kayıtlı ve hiçbir menüde değil, ama alarmlar ve saat başı çan çalmaya devam eder. Menüde yer tutmaz.'**
  String get modOffAlarmOldBody;

  /// Kapalı ST'nin sayfası (çekirdek dev18 ve üstü: kapalı ST'de kronometre ve geri sayım durur).
  ///
  /// In tr, this message translates to:
  /// **'Ayarları saatte kayıtlı, ama hiçbir menüde değil; kronometre ve geri sayım duraklar, sıfırlanmaz. ST bir menüye dönünce kaldıkları yerden sürerler. Kapalıyken uygulamadan da başlatılamazlar. Menüde yer tutmaz.'**
  String get modOffCountdownBody;

  /// Kapalı ST'nin sayfası, eski çekirdek (dev17 ve öncesi): menüde olmasa da geri sayım işler.
  ///
  /// In tr, this message translates to:
  /// **'Ayarları saatte kayıtlı ve hiçbir menüde değil, ama kronometre ve geri sayım işlemeye devam eder. Menüde yer tutmaz.'**
  String get modOffCountdownOldBody;

  /// Kapalı PL'nin sayfasında ek not.
  ///
  /// In tr, this message translates to:
  /// **'Kapalıyken geride kaldı uyarısı çalışmaz.'**
  String get modOffFindBody;

  /// Kumanda satırının altında: saat 'ERR X' dedi, çünkü ST hiçbir menüde değil (dev18'de kapalı ST'de kronometre ve geri sayım duraklar).
  ///
  /// In tr, this message translates to:
  /// **'Geri sayım yüzü kapalı: kronometre ve geri sayım başlatılamaz. Önce onu bir menüye ekle.'**
  String get runStOffInline;

  /// Modlar listesinde ve menü satırında değer: modül çöktü ya da bozuk, saat onu durdurdu ('Kapalı' değil).
  ///
  /// In tr, this message translates to:
  /// **'durdu'**
  String get valueStopped;

  /// Durmuş modülün sayfasının başlığı.
  ///
  /// In tr, this message translates to:
  /// **'Durdu.'**
  String get modStoppedTitle;

  /// Durmuş modülün açıklaması (çekirdek durumu 2 çöktü ya da 3 bozuk).
  ///
  /// In tr, this message translates to:
  /// **'Mod saatte çöktü ya da bozuldu; saat onu durdurdu, çalışmıyor. Yeniden başlatabilir ya da saatten kaldırabilirsin.'**
  String get modStoppedBody;

  /// Durmuş modül menüdeyse ek cümle.
  ///
  /// In tr, this message translates to:
  /// **'Menüdeki yeri duruyor ve yere sayılıyor; menüde silik görünür.'**
  String get modStoppedMenuBody;

  /// Durmuş modülü yeniden açar (çökmüşse açılır, bozuksa yeniden yüklenir).
  ///
  /// In tr, this message translates to:
  /// **'Yeniden başlat'**
  String get actionRestart;

  /// Yükleme olmadı: saat 'ERR Y UID' dedi (modül başka bir yuvada zaten kurulu).
  ///
  /// In tr, this message translates to:
  /// **'Bu mod saatte zaten kurulu; liste yenilendi, yeniden deneyebilirsin.'**
  String get modFaultUid;

  /// Yükleme olmadı: saat 'ERR Y STORE' dedi (deposunda yer yok ya da depo okunamıyor).
  ///
  /// In tr, this message translates to:
  /// **'Saatin deposu bu modu alamadı (yer kalmamış ya da depo okunamıyor); başka bir modu saatten kaldırıp yeniden dene.'**
  String get modFaultStore;

  /// Yükleme olmadı: saatin 16 modül yuvası dolu.
  ///
  /// In tr, this message translates to:
  /// **'Saatte yeni bir mod için yer kalmadı; bir modu saatten kaldırıp yeniden dene.'**
  String get modFaultNoSlot;

  /// Saatteki modülün kimliği doğrulanamadı (aynı mod iki yuvada ya da uid'siz kayıt): gizli veri (2F/HA anahtarı) gönderilmedi, silme yapılmadı.
  ///
  /// In tr, this message translates to:
  /// **'Saattekinin bu mod olduğu doğrulanamadı; güvenlik için anahtar gönderilmedi ve hiçbir şey silinmedi.'**
  String get modFaultUnverified;

  /// Modun yeri ekranının başlığı: kayıp ekranı.
  ///
  /// In tr, this message translates to:
  /// **'Kayıpken.'**
  String get modLostTitle;

  /// Saat yüzünün yeri neden değiştirilemez.
  ///
  /// In tr, this message translates to:
  /// **'Saat yüzü ana menünün ilk ekranıdır; yeri değişmez.'**
  String get modClockBody;

  /// 00 ekranı neden kapatılamaz.
  ///
  /// In tr, this message translates to:
  /// **'Ana menüde sabit: kapatılamaz, ikinci menüye gidemez; telefon saatle buradan eşleşir.'**
  String get modKeepBody;

  /// Kayıp ekranı neden menüde değil. after: lostAfter36h ya da lostAfter5d.
  ///
  /// In tr, this message translates to:
  /// **'Menüde durmaz; açıksa ve saat {after} boyunca telefonuna ya da bilgisayarına bağlanamazsa kendiliğinden görünür.'**
  String modLostBody(String after);

  /// Modun yeri satırı: Ana menü | İkinci menü | Kapalı.
  ///
  /// In tr, this message translates to:
  /// **'Yeri'**
  String get rowPlace;

  /// Modun kendi ayar sayfasına giden satır.
  ///
  /// In tr, this message translates to:
  /// **'Mod ayarları'**
  String get rowModeSettings;

  /// Sonradan eklenmiş bir modu saatten silme: satır ve onay ekranındaki bağlantı.
  ///
  /// In tr, this message translates to:
  /// **'Saatten kaldır'**
  String get actionRemoveFromWatch;

  /// Mod silme onayının başlığı (iki satır).
  ///
  /// In tr, this message translates to:
  /// **'Modu\nkaldır?'**
  String get removeModeTitle;

  /// Mod silme onayı.
  ///
  /// In tr, this message translates to:
  /// **'Mod saatten silinir. Modlar bölümünden yeniden yükleyebilirsin.'**
  String get removeModeBody;

  /// Yazılım ekranında ikincil bağlantı: telefona kaydedilmiş yazılım dosyalarını seçtirir.
  ///
  /// In tr, this message translates to:
  /// **'Dosyadan yükle'**
  String get actionPickFile;

  /// Saat güncelleme biletini reddetti (imza, kart sürümü ya da eski sürüm).
  ///
  /// In tr, this message translates to:
  /// **'Saat bu yazılımı kabul etmedi. Saattekiler değişmedi.'**
  String get updateRejectedBody;

  /// Seçilen dosyalar telefondaki kontrolden geçmedi; saate hiçbir şey gönderilmedi.
  ///
  /// In tr, this message translates to:
  /// **'Bu dosyalar BLE91 yazılımı değil ya da bu saate uymuyor.'**
  String get updateFileBadBody;

  /// İkinci menü modu PL: saatten telefonu çaldırır.
  ///
  /// In tr, this message translates to:
  /// **'Telefon - laptop'**
  String get modeFind;

  /// İkinci menü modu 2F: iki adımlı giriş kodlarını saat kendisi hesaplar.
  ///
  /// In tr, this message translates to:
  /// **'2FA kodları'**
  String get mode2fa;

  /// İkinci menü modu Ht: saatte basılan tuş telefona gider, telefon bir web isteği yapar.
  ///
  /// In tr, this message translates to:
  /// **'Telefondan istek'**
  String get modeHttp;

  /// İkinci menü modu HA: ürün adıdır, çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'Home Assistant'**
  String get modeHa;

  /// İkinci menü modu 8: A'ya basınca saat rastgele bir cevap gösterir.
  ///
  /// In tr, this message translates to:
  /// **'Karar topu'**
  String get modeBall;

  /// PL modunun sayfası. İki satır.
  ///
  /// In tr, this message translates to:
  /// **'Telefonu\nbul.'**
  String get findTitle;

  /// chip: saat ekranındaki yazı (PL), ters parça olarak çizilir. A saatin tuşudur.
  ///
  /// In tr, this message translates to:
  /// **'Saatte {chip} yüzünde A\'ya bas: telefon, arama gelince çalan zil sesiyle hemen çalar; sessizdeyken de duyulur. Yeniden basınca susar.'**
  String findBody(String chip);

  /// Telefondan uzaklaşınca saatin ötmesi.
  ///
  /// In tr, this message translates to:
  /// **'Geride kaldı uyarısı'**
  String get rowLeftBehind;

  /// Bağlantı kaç dakika koparsa saat öter. Seçenekler sayıdır.
  ///
  /// In tr, this message translates to:
  /// **'Uyarı (dk)'**
  String get rowLeftBehindAfter;

  /// Geride kaldı uyarısı açıkken.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı {minutes} dakika koparsa saat iki kez öter.'**
  String findLeftBody(int minutes);

  /// Saat telefonu çaldırdığında uygulamanın açtığı ekran.
  ///
  /// In tr, this message translates to:
  /// **'Çalıyor.'**
  String get ringTitle;

  /// No description provided for @ringBody.
  ///
  /// In tr, this message translates to:
  /// **'Saat telefonu arıyor. Bulunca sustur.'**
  String get ringBody;

  /// Çalan telefonu susturur.
  ///
  /// In tr, this message translates to:
  /// **'Sustur'**
  String get actionStopRing;

  /// 2FA sayfası, hiç hesap yokken.
  ///
  /// In tr, this message translates to:
  /// **'Hesap\nyok.'**
  String get totpNoneTitle;

  /// 2FA sayfası: saatteki hesap sayısı.
  ///
  /// In tr, this message translates to:
  /// **'{count} hesap.'**
  String totpCountTitle(int count);

  /// No description provided for @totpBody.
  ///
  /// In tr, this message translates to:
  /// **'Kodu saat kendisi hesaplar, telefon gerekmez. Anahtar saate yazılır, telefonda kalmaz.'**
  String get totpBody;

  /// 2FA sayfası: saatteki tuşlar. chip: saat ekranındaki yazı (2F), ters parça olarak çizilir. A, L, M saatin tuşlarıdır.
  ///
  /// In tr, this message translates to:
  /// **'Saatte {chip} yüzünde hesabın adı görünür. A sonraki hesaba geçer, L kodu gösterir, yine L adlara döner; kod açıkken A bir şey yapmaz. Kod yüzden çıkınca kapanır; M her zaman sonraki moda geçer.'**
  String totpKeysBody(String chip);

  /// No description provided for @actionAddAccount.
  ///
  /// In tr, this message translates to:
  /// **'Hesap ekle'**
  String get actionAddAccount;

  /// Hesap ekleme, 1. adım.
  ///
  /// In tr, this message translates to:
  /// **'Anahtar?'**
  String get totpKeyTitle;

  /// No description provided for @totpKeyHint.
  ///
  /// In tr, this message translates to:
  /// **'Sitenin 2FA ayarında verdiği anahtarı yapıştır.'**
  String get totpKeyHint;

  /// Ekran okuyucu: anahtar alanının adı.
  ///
  /// In tr, this message translates to:
  /// **'2FA anahtarı'**
  String get a11yTotpKey;

  /// Hesap ekleme, 2. adım: saatin ana satırında görünecek ad.
  ///
  /// In tr, this message translates to:
  /// **'Saatteki\nad?'**
  String get totpLabelTitle;

  /// No description provided for @totpLabelHint.
  ///
  /// In tr, this message translates to:
  /// **'Saatte hesabın adı olarak görünür: en çok 6 harf, rakam ya da tire.'**
  String get totpLabelHint;

  /// Ekran okuyucu: 2FA hesabının saatteki adının alanı.
  ///
  /// In tr, this message translates to:
  /// **'Saatteki ad'**
  String get a11yTotpLabel;

  /// Ekran okuyucu: adın saatteki önizlemesi. name: yazılan ad.
  ///
  /// In tr, this message translates to:
  /// **'Saatte: {name}'**
  String a11yTotpPreview(String name);

  /// Ad önizlemesinin altında, engellemeyen not. letters: o hanede başka harfe benzeyen karakterler, virgülle.
  ///
  /// In tr, this message translates to:
  /// **'Saatte farklı görünebilir: {letters}. 1. ve 3. hanede üst ve alt çizgi birlikte yanar.'**
  String totpNameOdd(String letters);

  /// No description provided for @totpAccountBody.
  ///
  /// In tr, this message translates to:
  /// **'Kod 30 saniyede bir değişir. Saat saatini telefondan aldığı için kod doğru kalır.'**
  String get totpAccountBody;

  /// 2FA hesabı: saatin ana satırında görünen ad (en çok 6 karakter).
  ///
  /// In tr, this message translates to:
  /// **'Saatteki ad'**
  String get rowWatchName;

  /// Hesabın eklendiği gün.
  ///
  /// In tr, this message translates to:
  /// **'Eklendi'**
  String get rowAdded;

  /// No description provided for @actionDeleteFromWatch.
  ///
  /// In tr, this message translates to:
  /// **'Saatten sil'**
  String get actionDeleteFromWatch;

  /// 2FA hesabı: yalnız saatteki adı değiştirir; anahtar istenmez.
  ///
  /// In tr, this message translates to:
  /// **'Saatteki adı değiştir'**
  String get actionRenameOnWatch;

  /// 2FA hesabının saatteki adını değiştirme ekranı.
  ///
  /// In tr, this message translates to:
  /// **'Yeni ad?'**
  String get totpRenameTitle;

  /// No description provided for @totpRenameHint.
  ///
  /// In tr, this message translates to:
  /// **'Yalnız saatte görünen ad değişir; anahtar saatte kalır. En çok 6 harf, rakam ya da tire.'**
  String get totpRenameHint;

  /// No description provided for @totpDeleteTitle.
  ///
  /// In tr, this message translates to:
  /// **'Hesabı\nsil?'**
  String get totpDeleteTitle;

  /// No description provided for @totpDeleteBody.
  ///
  /// In tr, this message translates to:
  /// **'Anahtar saatten silinir; telefonda kopyası yok. Yeniden eklemek için siteden yeni anahtar gerekir.'**
  String get totpDeleteBody;

  /// Telefondan istek sayfası, hiçbir tuşa istek bağlı değilken.
  ///
  /// In tr, this message translates to:
  /// **'Boş.'**
  String get httpNoneTitle;

  /// Kaç tuşa istek bağlı.
  ///
  /// In tr, this message translates to:
  /// **'{count} istek.'**
  String httpCountTitle(int count);

  /// chip: saat ekranındaki yazı (Ht).
  ///
  /// In tr, this message translates to:
  /// **'Saatte {chip} yüzünde basılan tuş telefona gider; telefon isteği yapar, sonucu saate yazar. Telefon bağlı olmalı.'**
  String httpBody(String chip);

  /// Saatin A tuşu, kısa basış. Tuş adı çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'A'**
  String get keyA;

  /// Saatin A tuşu, uzun basış.
  ///
  /// In tr, this message translates to:
  /// **'A uzun'**
  String get keyALong;

  /// Saatin L tuşu, kısa basış. Tuş adı çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'L'**
  String get keyL;

  /// Saatin L tuşu, uzun basış.
  ///
  /// In tr, this message translates to:
  /// **'L uzun'**
  String get keyLLong;

  /// Tuşa istek bağlı değil.
  ///
  /// In tr, this message translates to:
  /// **'boş'**
  String get valueEmpty;

  /// No description provided for @httpEditTitle.
  ///
  /// In tr, this message translates to:
  /// **'İstek?'**
  String get httpEditTitle;

  /// No description provided for @httpEditHint.
  ///
  /// In tr, this message translates to:
  /// **'Adresi yaz. Saat sonucun ilk 6 harfini gösterir.'**
  String get httpEditHint;

  /// Ekran okuyucu: adres alanının adı.
  ///
  /// In tr, this message translates to:
  /// **'İstek adresi'**
  String get a11yHttpUrl;

  /// HTTP yöntemi; seçenekler (GET, POST) çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'Yöntem'**
  String get rowMethod;

  /// Saatte ne görünür.
  ///
  /// In tr, this message translates to:
  /// **'Saatte'**
  String get rowOnWatch;

  /// Saatte yanıtın durum kodu görünür (200 gibi).
  ///
  /// In tr, this message translates to:
  /// **'Kod'**
  String get httpShowCode;

  /// Saatte yanıtın kendisi görünür.
  ///
  /// In tr, this message translates to:
  /// **'Yanıt'**
  String get httpShowReply;

  /// Telefonda saklanır, saate yazılmaz.
  ///
  /// In tr, this message translates to:
  /// **'Kaydet'**
  String get actionSave;

  /// Tuşa bağlı isteği siler; telefonda saklandığı için onay istemez.
  ///
  /// In tr, this message translates to:
  /// **'Tuşu boşalt'**
  String get actionClearButton;

  /// Home Assistant sayfası, anahtar saatteyken.
  ///
  /// In tr, this message translates to:
  /// **'Hazır.'**
  String get haReadyTitle;

  /// No description provided for @haNoKeyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Anahtar\nyok.'**
  String get haNoKeyTitle;

  /// BTHome bir ürün adıdır, çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'Saat Home Assistant\'a telefonsuz yayın yapar: A ve L\'de tek, çift ve uzun basış. Home Assistant\'ta BTHome cihazı olarak eklenir.'**
  String get haBody;

  /// No description provided for @rowDevice.
  ///
  /// In tr, this message translates to:
  /// **'Cihaz'**
  String get rowDevice;

  /// No description provided for @rowKey.
  ///
  /// In tr, this message translates to:
  /// **'Anahtar'**
  String get rowKey;

  /// Yeni şifreleme anahtarı üretir ve saate yazar.
  ///
  /// In tr, this message translates to:
  /// **'Anahtar üret'**
  String get actionMakeKey;

  /// No description provided for @haKeyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Anahtar.'**
  String get haKeyTitle;

  /// No description provided for @haKeyBody.
  ///
  /// In tr, this message translates to:
  /// **'Home Assistant cihazı eklerken bu anahtarı sorar. Kimseyle paylaşma.'**
  String get haKeyBody;

  /// No description provided for @actionCopy.
  ///
  /// In tr, this message translates to:
  /// **'Kopyala'**
  String get actionCopy;

  /// Ekran okuyucu duyurusu.
  ///
  /// In tr, this message translates to:
  /// **'Kopyalandı.'**
  String get a11yCopied;

  /// No description provided for @actionNewKey.
  ///
  /// In tr, this message translates to:
  /// **'Yeni anahtar üret'**
  String get actionNewKey;

  /// No description provided for @haNewTitle.
  ///
  /// In tr, this message translates to:
  /// **'Yeni\nanahtar?'**
  String get haNewTitle;

  /// No description provided for @haNewBody.
  ///
  /// In tr, this message translates to:
  /// **'Eski anahtar çalışmaz olur; Home Assistant\'ta yenisini girmen gerekir.'**
  String get haNewBody;

  /// Karar topu sayfası.
  ///
  /// In tr, this message translates to:
  /// **'Sor.'**
  String get ballTitle;

  /// chip: saat ekranındaki yazı (8).
  ///
  /// In tr, this message translates to:
  /// **'Soruyu içinden sor, saatte {chip} yüzünde A\'ya bas. Saat beş cevaptan birini gösterir.'**
  String ballBody(String chip);

  /// Saatteki YES cevabının anlamı.
  ///
  /// In tr, this message translates to:
  /// **'evet'**
  String get ballYes;

  /// Saatteki nO cevabının anlamı.
  ///
  /// In tr, this message translates to:
  /// **'hayır'**
  String get ballNo;

  /// Saatteki 50-50 cevabının anlamı.
  ///
  /// In tr, this message translates to:
  /// **'yarı yarıya'**
  String get ballHalf;

  /// Saatteki SurE cevabının anlamı.
  ///
  /// In tr, this message translates to:
  /// **'kesin'**
  String get ballSure;

  /// Saatteki SOOn cevabının anlamı.
  ///
  /// In tr, this message translates to:
  /// **'yakında'**
  String get ballSoon;

  /// Mod sayfasındaki satır: modun saatte yazdığı yazıları açar.
  ///
  /// In tr, this message translates to:
  /// **'Ekran yazıları'**
  String get rowScreenTexts;

  /// Yazı listesi ekranının başlığı (iki satır).
  ///
  /// In tr, this message translates to:
  /// **'Ekran\nyazıları'**
  String get textsTitle;

  /// Satır değeri: moddaki yazı sayısı.
  ///
  /// In tr, this message translates to:
  /// **'{count} yazı'**
  String valueTexts(int count);

  /// Satır değeri: düzeltilmiş yazı sayısı.
  ///
  /// In tr, this message translates to:
  /// **'{count} değişti'**
  String valueTextsChanged(int count);

  /// Listede düzeltilmiş yazının yanındaki küçük not.
  ///
  /// In tr, this message translates to:
  /// **'değişti'**
  String get textChanged;

  /// Liste grubu: saat yüzünün Türkçe gün adları.
  ///
  /// In tr, this message translates to:
  /// **'Türkçe gün adları'**
  String get groupDaysTr;

  /// Liste grubu: saat yüzünün İngilizce gün adları.
  ///
  /// In tr, this message translates to:
  /// **'İngilizce gün adları'**
  String get groupDaysEn;

  /// Yazı listesi grubu: saat yüzünün Almanca gün adları.
  ///
  /// In tr, this message translates to:
  /// **'Almanca gün adları'**
  String get groupDaysDe;

  /// Liste grubu: ekranın sol üstündeki iki hane.
  ///
  /// In tr, this message translates to:
  /// **'Sol üst'**
  String get groupTopLeft;

  /// Liste grubu: ekranın altı haneli ana satırı.
  ///
  /// In tr, this message translates to:
  /// **'Ana satır'**
  String get groupMainLine;

  /// Liste grubu: eşleşme ve Bluetooth açma/kapama ekranları (hangi yüzde olursa olsun).
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth'**
  String get groupBluetooth;

  /// Yazı: modun sol üstteki adı.
  ///
  /// In tr, this message translates to:
  /// **'Mod adı'**
  String get txtModeName;

  /// Yazı: kronometrenin sol üstteki adı (ST).
  ///
  /// In tr, this message translates to:
  /// **'Kronometre'**
  String get txtStopwatch;

  /// Yazı: ekran uykusu kapalıyken (nOSLEP).
  ///
  /// In tr, this message translates to:
  /// **'Uyku kapalı'**
  String get txtSleepOff;

  /// Yazı: ekran gece uyurken (23-7).
  ///
  /// In tr, this message translates to:
  /// **'Gece uykusu'**
  String get txtSleepNight;

  /// Yazı: ekran hep uyurken (ALL).
  ///
  /// In tr, this message translates to:
  /// **'Hep uyku'**
  String get txtSleepAlways;

  /// Yazı: pil sayfasında kalan günün önündeki d.
  ///
  /// In tr, this message translates to:
  /// **'Kalan gün işareti'**
  String get txtDaysMark;

  /// Yazı: kalan gün hesaplanamadığında çıkan çizgiler.
  ///
  /// In tr, this message translates to:
  /// **'Kalan gün bilinmiyor'**
  String get txtDaysUnknown;

  /// Yazı: uyku süresinin yanındaki SEC.
  ///
  /// In tr, this message translates to:
  /// **'Saniye'**
  String get txtSeconds;

  /// Yazı: Bluetooth ekranlarının sol üstündeki bL.
  ///
  /// In tr, this message translates to:
  /// **'İşaret'**
  String get txtMark;

  /// Yazı: eşleşme penceresi açıkken (OPEn).
  ///
  /// In tr, this message translates to:
  /// **'Eşleşme açık'**
  String get txtPairOpen;

  /// Yazı: Bluetooth açıldığında (On).
  ///
  /// In tr, this message translates to:
  /// **'Açıldı'**
  String get txtBtOn;

  /// Yazı: Bluetooth kapandığında (OFF).
  ///
  /// In tr, this message translates to:
  /// **'Kapandı'**
  String get txtBtOff;

  /// Yazı: eşleşme olmadığında (Err).
  ///
  /// In tr, this message translates to:
  /// **'Eşleşme olmadı'**
  String get txtPairFail;

  /// Yazı: kayıp ekranının ilk sayfası (LOSt).
  ///
  /// In tr, this message translates to:
  /// **'Kayıp'**
  String get txtLost;

  /// Yazı: kayıp ekranının ikinci sayfası (CHAt).
  ///
  /// In tr, this message translates to:
  /// **'Mesaj'**
  String get txtMessage;

  /// Yazı: telefon bağlıyken (PHOnE).
  ///
  /// In tr, this message translates to:
  /// **'Telefon bağlı'**
  String get txtPhoneLinked;

  /// Yazı: telefon bağlı değilken (----).
  ///
  /// In tr, this message translates to:
  /// **'Telefon yok'**
  String get txtNoPhone;

  /// Yazı: telefon çalarken (rInG).
  ///
  /// In tr, this message translates to:
  /// **'Çalıyor'**
  String get txtRinging;

  /// Yazı: saatte Bluetooth kapalıyken (nO bL).
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth kapalı'**
  String get txtBluetoothOff;

  /// Yazı: geride kaldı uyarısı açıldığında (L On).
  ///
  /// In tr, this message translates to:
  /// **'Uyarı açık'**
  String get txtAlertOn;

  /// Yazı: geride kaldı uyarısı kapandığında (L OFF).
  ///
  /// In tr, this message translates to:
  /// **'Uyarı kapalı'**
  String get txtAlertOff;

  /// Yazı: saatte 2FA hesabı yokken (nOnE).
  ///
  /// In tr, this message translates to:
  /// **'Hesap yok'**
  String get txtNoAccounts;

  /// Yazı: saat ayarlanmamışken kod yerine çıkan çizgiler.
  ///
  /// In tr, this message translates to:
  /// **'Saat ayarlı değil'**
  String get txtTimeNotSet;

  /// Yazı: tuşa basılmasını bekleyen yüz.
  ///
  /// In tr, this message translates to:
  /// **'Bekliyor'**
  String get txtWaiting;

  /// Yazı: istek gönderildiğinde.
  ///
  /// In tr, this message translates to:
  /// **'Gönderildi'**
  String get txtSent;

  /// Yazı: isteğe cevap gelmediğinde (Err).
  ///
  /// In tr, this message translates to:
  /// **'Cevap yok'**
  String get txtNoReply;

  /// Yazı: Home Assistant anahtarı yokken (nO KEY).
  ///
  /// In tr, this message translates to:
  /// **'Anahtar yok'**
  String get txtNoKey;

  /// Yazı: Home Assistant hazırken (rEAdY).
  ///
  /// In tr, this message translates to:
  /// **'Hazır'**
  String get txtReady;

  /// Yazı: Home Assistant'a gönderilemediğinde (Err).
  ///
  /// In tr, this message translates to:
  /// **'Gönderilemedi'**
  String get txtNotSent;

  /// Yazı: karar topunun cevabı (YES).
  ///
  /// In tr, this message translates to:
  /// **'Evet'**
  String get txtYes;

  /// Yazı: karar topunun cevabı (nO).
  ///
  /// In tr, this message translates to:
  /// **'Hayır'**
  String get txtNo;

  /// Yazı: karar topunun cevabı (50-50).
  ///
  /// In tr, this message translates to:
  /// **'Yarı yarıya'**
  String get txtHalf;

  /// Yazı: karar topunun cevabı (SurE).
  ///
  /// In tr, this message translates to:
  /// **'Kesin'**
  String get txtSure;

  /// Yazı: karar topunun cevabı (SOOn).
  ///
  /// In tr, this message translates to:
  /// **'Yakında'**
  String get txtSoon;

  /// Düzenleyici: yazının saatteki yeri.
  ///
  /// In tr, this message translates to:
  /// **'Sol üstteki iki hane'**
  String get placeTopLeft;

  /// Düzenleyici: yazının saatteki yeri.
  ///
  /// In tr, this message translates to:
  /// **'Ana satırın altı hanesi'**
  String get placeMainLine;

  /// Düzenleyici: yazının saatteki yeri, tek hane.
  ///
  /// In tr, this message translates to:
  /// **'Ana satırın {digit}. hanesi'**
  String placeMainOne(int digit);

  /// Düzenleyici: yazının saatteki yeri, iki hane.
  ///
  /// In tr, this message translates to:
  /// **'Ana satırın {first}. ve {second}. hanesi'**
  String placeMainTwo(int first, int second);

  /// Düzenleyicinin ipucu.
  ///
  /// In tr, this message translates to:
  /// **'Bir çizgiye dokun: yanar ya da söner.'**
  String get editTextHint;

  /// Düzenleyici: ilk hanenin birlikte yanan çizgisi.
  ///
  /// In tr, this message translates to:
  /// **'Ortadaki dikey çizgi iki parça görünür, tek teldir.'**
  String get tieMiddle;

  /// Düzenleyici: ikinci hanenin birlikte yanan çizgileri.
  ///
  /// In tr, this message translates to:
  /// **'İkinci hanede sağdaki iki dikey çizgi tek teldir, soldaki ikisi de: ikişer ikişer yanarlar.'**
  String get tieSecond;

  /// Düzenleyici: ana satırın 1. ya da 3. hanesi.
  ///
  /// In tr, this message translates to:
  /// **'{digit}. hanede üst ve alt çizgi tek teldir: biri yanarsa öteki de yanar.'**
  String tieTopBottomOne(int digit);

  /// Düzenleyici: ana satırın 1. ve 3. hanesi.
  ///
  /// In tr, this message translates to:
  /// **'{first}. ve {second}. hanede üst ve alt çizgi tek teldir: biri yanarsa öteki de yanar.'**
  String tieTopBottomTwo(int first, int second);

  /// Düzenleyici: yazılan harflerin çizgileriyle başlar.
  ///
  /// In tr, this message translates to:
  /// **'Harfle başla'**
  String get rowStartFromLetters;

  /// Düzenleyici: çizgileri varsayılana döndürür.
  ///
  /// In tr, this message translates to:
  /// **'Geri al'**
  String get actionReset;

  /// Düzenleyici: çizgileri 10 saniye saatte gösterir, kaydetmez.
  ///
  /// In tr, this message translates to:
  /// **'Saatte göster'**
  String get actionShowOnWatch;

  /// Düzenleyici: çizgiler saatte görünürken bağlantının yazısı.
  ///
  /// In tr, this message translates to:
  /// **'Saatte görünüyor'**
  String get statusShowingOnWatch;

  /// Düzenleyici: hanenin çizgileri hiçbir harfe karşılık gelmiyor.
  ///
  /// In tr, this message translates to:
  /// **'özel'**
  String get readCustom;

  /// Düzenleyici: hanenin bütün çizgileri sönük.
  ///
  /// In tr, this message translates to:
  /// **'boş'**
  String get readBlank;

  /// Ekran okuyucu: düzenleyicide önceki yazıya geçer.
  ///
  /// In tr, this message translates to:
  /// **'Önceki yazı'**
  String get a11yPrevText;

  /// Ekran okuyucu: düzenleyicide sonraki yazıya geçer.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki yazı'**
  String get a11yNextText;

  /// Ekran okuyucu: düzenleyicinin sağ üstündeki küçük ekran.
  ///
  /// In tr, this message translates to:
  /// **'Saatte yeri: {place}'**
  String a11yTextPlace(String place);

  /// Ekran okuyucu: hane seçme parçası.
  ///
  /// In tr, this message translates to:
  /// **'{digit}. hane'**
  String a11yDigit(int digit);

  /// Ekran okuyucu: dokunulabilir çizgi.
  ///
  /// In tr, this message translates to:
  /// **'{digit}. hane, {wire}'**
  String a11yWire(int digit, String wire);

  /// Çizgi adı (a).
  ///
  /// In tr, this message translates to:
  /// **'üst'**
  String get segTop;

  /// Çizgi adı (b).
  ///
  /// In tr, this message translates to:
  /// **'sağ üst'**
  String get segUpperRight;

  /// Çizgi adı (c).
  ///
  /// In tr, this message translates to:
  /// **'sağ alt'**
  String get segLowerRight;

  /// Çizgi adı (d).
  ///
  /// In tr, this message translates to:
  /// **'alt'**
  String get segBottom;

  /// Çizgi adı (e).
  ///
  /// In tr, this message translates to:
  /// **'sol alt'**
  String get segLowerLeft;

  /// Çizgi adı (f).
  ///
  /// In tr, this message translates to:
  /// **'sol üst'**
  String get segUpperLeft;

  /// Çizgi adı (g).
  ///
  /// In tr, this message translates to:
  /// **'orta'**
  String get segMiddle;

  /// Çizgi adı (h, yalnız ilk hane).
  ///
  /// In tr, this message translates to:
  /// **'orta dikey'**
  String get segMiddleVertical;

  /// Çizgi adı: hanenin noktası.
  ///
  /// In tr, this message translates to:
  /// **'nokta'**
  String get segDot;

  /// Çizgi adı: ikinci hanenin sağdaki tek teli.
  ///
  /// In tr, this message translates to:
  /// **'sağdaki iki dikey'**
  String get segRightPair;

  /// Çizgi adı: ikinci hanenin soldaki tek teli.
  ///
  /// In tr, this message translates to:
  /// **'soldaki iki dikey'**
  String get segLeftPair;

  /// Çizgi adı: aynı teldeki üst ve alt çizgi.
  ///
  /// In tr, this message translates to:
  /// **'üst ve alt'**
  String get segTopBottom;

  /// Çizgi adı: aynı teldeki üç çizgi (sağ üstteki tarihin ilk hanesi).
  ///
  /// In tr, this message translates to:
  /// **'üst, alt ve orta'**
  String get segTopBottomMiddle;

  /// Düzenleyici: saatteki 32 kaydın hepsi dolu.
  ///
  /// In tr, this message translates to:
  /// **'Saatte yer kalmadı: en çok 32 yazı düzeltilebilir.'**
  String get textsNoneFree;

  /// Ayarlar (yalnız Mac): Mac kilidi ekranını açar.
  ///
  /// In tr, this message translates to:
  /// **'Mac kilidi'**
  String get rowMacLock;

  /// Mac kilidi ekranı başlığı (iki satır).
  ///
  /// In tr, this message translates to:
  /// **'Mac\'i\nkilitle.'**
  String get macLockTitle;

  /// Mac kilidi ekranı açıklaması.
  ///
  /// In tr, this message translates to:
  /// **'Saat bu Mac\'e bağlıyken çalışır, pencere kapalıyken de. Yalnız kilitler; açmak için parolan gerekir.'**
  String get macLockBody;

  /// Bağlantı kopunca kilit açıkken: ne zaman kilitlendiği.
  ///
  /// In tr, this message translates to:
  /// **'Saatle bağlantı koptuğu an kilitlenir, Mac\'i kullanıyor olsan bile. Sinyal gücüne bakmaz.'**
  String get macLockAwayBody;

  /// Satır: saatte PL yüzünde A Mac'i kilitler (telefonu bul yerine).
  ///
  /// In tr, this message translates to:
  /// **'Saatten kilitle'**
  String get rowMacLockFind;

  /// Satır: saatle bağlantı kopunca Mac kilitlenir.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kopunca kilitle'**
  String get rowMacLockAway;

  /// Düğme: Mac'i hemen kilitler (deneme).
  ///
  /// In tr, this message translates to:
  /// **'Şimdi kilitle'**
  String get actionLockNow;

  /// PL sayfası (Mac, saatten kilit açık): A Mac'i kilitler.
  ///
  /// In tr, this message translates to:
  /// **'Saatte {chip} yüzünde A\'ya bas: Mac hemen kilitlenir.'**
  String findBodyMac(String chip);

  /// PL sayfası, Mac, Saatten kilitle kapalıyken: saatteki A Mac'te hiçbir şey yapmaz.
  ///
  /// In tr, this message translates to:
  /// **'Saatten kilitle kapalı: saatte {chip} yüzünde A\'ya basınca Mac bir şey yapmaz. Açmak için Ayarlar > Mac kilidi.'**
  String findBodyMacOff(String chip);

  /// Alarmın günleri: hepsi. Satırda küçük yazı.
  ///
  /// In tr, this message translates to:
  /// **'her gün'**
  String get alarmDaily;

  /// Alarmın günleri: pazartesi–cuma.
  ///
  /// In tr, this message translates to:
  /// **'hafta içi'**
  String get alarmWeekdays;

  /// Alarmın günleri: cumartesi ve pazar.
  ///
  /// In tr, this message translates to:
  /// **'hafta sonu'**
  String get alarmWeekend;

  /// Alarmın hiç günü yok: bir kez çalar, sonra kapanır.
  ///
  /// In tr, this message translates to:
  /// **'tek sefer'**
  String get alarmOnce;

  /// Alarm listesi. chip: saatteki yüzün yazısı (AL), ters parça olarak çizilir.
  ///
  /// In tr, this message translates to:
  /// **'{chip} işaretli alarm saatin tuşlarıyla da kurulur.'**
  String alarmsBody(String chip);

  /// Alarm listesinde, başlıktaki saatin altında. day: günün tam adı.
  ///
  /// In tr, this message translates to:
  /// **'Sıradaki alarm: {day}.'**
  String alarmNext(String day);

  /// Alarm düzenleyici.
  ///
  /// In tr, this message translates to:
  /// **'Hiç gün seçmezsen bir kez çalar.'**
  String get alarmEditBody;

  /// Alarm düzenleyici, erteleme açıkken.
  ///
  /// In tr, this message translates to:
  /// **'Çalarken sol üst tuş 5 dakika erteler, öbür tuşlar kapatır.'**
  String get alarmSnoozeBody;

  /// Alarm düzenleyici: gün seçimi.
  ///
  /// In tr, this message translates to:
  /// **'Günler'**
  String get rowDays;

  /// Alarmın bip ritmi.
  ///
  /// In tr, this message translates to:
  /// **'Ritim'**
  String get rowTune;

  /// Ritim: Casio gibi dört hızlı bip.
  ///
  /// In tr, this message translates to:
  /// **'Klasik'**
  String get tuneClassic;

  /// Ritim: saniyede bir bip.
  ///
  /// In tr, this message translates to:
  /// **'Yavaş'**
  String get tuneSlow;

  /// Ritim: aralıksız hızlı bip.
  ///
  /// In tr, this message translates to:
  /// **'Hızlı'**
  String get tuneFast;

  /// Ritim: yavaş başlar, hızlanır.
  ///
  /// In tr, this message translates to:
  /// **'Artan'**
  String get tuneRising;

  /// Alarm düzenleyici: ertelenebilir mi.
  ///
  /// In tr, this message translates to:
  /// **'Erteleme'**
  String get rowSnooze;

  /// Seçili ritmi saatte 2 sn çalar.
  ///
  /// In tr, this message translates to:
  /// **'Saatte çal'**
  String get actionPlayOnWatch;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'Alarm ekle'**
  String get actionAddAlarm;

  /// Satır.
  ///
  /// In tr, this message translates to:
  /// **'Alarmı sil'**
  String get actionDeleteAlarm;

  /// Ekran okuyucu: alarmın aç/kapa parçalarının adı.
  ///
  /// In tr, this message translates to:
  /// **'Alarm {time}'**
  String a11yAlarmOnOff(String time);

  /// Saat her bağlantıda bu cihazın saatine ayarlanır.
  ///
  /// In tr, this message translates to:
  /// **'Otomatik'**
  String get optAuto;

  /// Saat kendiliğinden ayarlanmaz.
  ///
  /// In tr, this message translates to:
  /// **'Elle'**
  String get optManual;

  /// Satır.
  ///
  /// In tr, this message translates to:
  /// **'Saati elle ayarla'**
  String get actionSetTime;

  /// Saat ayarı sayfası, otomatik ayar kapalı.
  ///
  /// In tr, this message translates to:
  /// **'Elle.'**
  String get timeManualTitle;

  /// Otomatik ayar kapalıyken.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantıda saat değiştirilmez. Gerçek saatten farklı kurarsan 2FA kodları geçersiz olur.'**
  String get timeManualBody;

  /// Elle saat ayarı sayfası. date: seçilen tarih.
  ///
  /// In tr, this message translates to:
  /// **'{date}. Yazınca otomatik ayar kapanır.'**
  String timeSetBody(String date);

  /// Artır-azalt satırı.
  ///
  /// In tr, this message translates to:
  /// **'Gün'**
  String get unitDay;

  /// Artır-azalt satırı.
  ///
  /// In tr, this message translates to:
  /// **'Ay'**
  String get unitMonth;

  /// Artır-azalt satırı.
  ///
  /// In tr, this message translates to:
  /// **'Yıl'**
  String get unitYear;

  /// Satır: saatteki kronometre.
  ///
  /// In tr, this message translates to:
  /// **'Kronometre'**
  String get rowStopwatch;

  /// Geri sayım için hazır süreler.
  ///
  /// In tr, this message translates to:
  /// **'Hazır (dk)'**
  String get rowPresets;

  /// Kronometre ve geri sayım düğmesi.
  ///
  /// In tr, this message translates to:
  /// **'Başlat'**
  String get runStart;

  /// Çalışan geri sayımın düğmesi.
  ///
  /// In tr, this message translates to:
  /// **'Duraklat'**
  String get runPause;

  /// Çalışan kronometrenin düğmesi.
  ///
  /// In tr, this message translates to:
  /// **'Durdur'**
  String get runStop;

  /// Kronometre ve geri sayım düğmesi.
  ///
  /// In tr, this message translates to:
  /// **'Sıfırla'**
  String get runReset;

  /// Saat bağlı değilken Ana menü ve İkinci menü görünümünde tek cümle (ekleme orada yok). when: valueToday ya da valueYesterday.
  ///
  /// In tr, this message translates to:
  /// **'Saat bağlı değil (son okuma {when}); sıralamak ve kaldırmak için yakına getir.'**
  String menuOffBody(String when);

  /// Saat bağlı değilken Modlar görünümünde tek cümle. when: valueToday ya da valueYesterday.
  ///
  /// In tr, this message translates to:
  /// **'Saat bağlı değil (son okuma {when}); mod yüklemek ya da yerini değiştirmek için yakına getir.'**
  String modesOffBody(String when);

  /// Açılış ekranında, sahip kartı boşken kartın yerindeki küçük bağlantı; sahiplik ekranını açar.
  ///
  /// In tr, this message translates to:
  /// **'Sahiplik ekle'**
  String get ownerAdd;

  /// Başlık: sahiplik ekranı, saatte kart yokken.
  ///
  /// In tr, this message translates to:
  /// **'Sahibi?'**
  String get ownerEmptyTitle;

  /// Başlık: saati bulan kişinin ekranı (eşleşmemiş uygulama, saatte sahip kartı var).
  ///
  /// In tr, this message translates to:
  /// **'Sahibi\nvar.'**
  String get ownerFoundTitle;

  /// Sahiplik ekranında alan adı (isteğe bağlı).
  ///
  /// In tr, this message translates to:
  /// **'Ad soyad'**
  String get ownerFieldName;

  /// Sahiplik ekranında alan adı (isteğe bağlı).
  ///
  /// In tr, this message translates to:
  /// **'E-posta'**
  String get ownerFieldMail;

  /// Sahiplik ekranında alan adı (isteğe bağlı).
  ///
  /// In tr, this message translates to:
  /// **'Telefon'**
  String get ownerFieldPhone;

  /// Sahiplik ekranının açıklaması (her zaman).
  ///
  /// In tr, this message translates to:
  /// **'Saatini kaybedersen bulan kişi sana ulaşabilsin diye. Yazdıkların saatte saklanır; BLE91 uygulamasıyla saate bağlanan herkes görür. Yalnız göstermek istediklerini yaz.'**
  String get ownerBody;

  /// Sahiplik ekranı, yalnız saatte kart varken ikinci paragraf.
  ///
  /// In tr, this message translates to:
  /// **'Silmek için alanı boşalt ve saate yaz.'**
  String get ownerClearBody;

  /// Saati bulan kişinin ekranındaki tek gövde (kartın altında; e-posta ve telefon düz yazı).
  ///
  /// In tr, this message translates to:
  /// **'Bulduysan haber ver.'**
  String get ownerFoundBody;

  /// Bağlantı: saati bulan kişinin ekranında; sahibi yeni cihazdan bağlanıyorsa eşleşmeye devam eder.
  ///
  /// In tr, this message translates to:
  /// **'Bu saat benim'**
  String get ownerMineAction;

  /// Sahiplik ekranında, alanın altında hata: alanda saatin reddettiği bir karakter var.
  ///
  /// In tr, this message translates to:
  /// **'Saat bu alandaki bir karakteri kabul etmez (| ya da görünmez bir denetim veya yön karakteri); onu sil.'**
  String get ownerBadChar;

  /// Olmadı sayfası: saat sahip kartı alanına ERR OW dedi.
  ///
  /// In tr, this message translates to:
  /// **'Saat bir alanı kabul etmedi: geçersiz bir karakter var ya da çok uzun. Yazılmayan alanlar değişmedi.'**
  String get ownerFaultInvalid;

  /// Olmadı sayfası: saat sahip kartına ERR OW STORE dedi.
  ///
  /// In tr, this message translates to:
  /// **'Saatte yer yok; kart yazılamadı. Yazılmayan alanlar değişmedi.'**
  String get ownerFaultStore;

  /// Ekran okuyucu: açılış ekranındaki sahip kartı (dokununca sahiplik ekranı). lines: dolu satırlar, virgülle.
  ///
  /// In tr, this message translates to:
  /// **'Sahiplik, {lines}. Düzenle'**
  String a11yOwnerCard(String lines);

  /// Ekran okuyucu: saat bağlı değilken açılış ekranındaki sahip kartı (salt okunur). lines: dolu satırlar, virgülle.
  ///
  /// In tr, this message translates to:
  /// **'Sahiplik, {lines}'**
  String a11yOwnerCardOff(String lines);

  /// Ekran okuyucu: saati bulan kişinin ekranındaki kartın grubu.
  ///
  /// In tr, this message translates to:
  /// **'Saatin sahibi'**
  String get a11yOwnerFound;

  /// Modlar listesinin en altındaki satır (saat bağlıyken): başka yazarın mod dosyasını (.romod) seçtirir.
  ///
  /// In tr, this message translates to:
  /// **'Dosyadan mod ekle'**
  String get importRow;

  /// Dosyadan eklenen modun adı saatten okunamadığında (saat yazılımı dev19). Önüne uygulama "*" koyar. slot: saatteki yeri.
  ///
  /// In tr, this message translates to:
  /// **'Mod {slot}'**
  String foreignModeFallback(int slot);

  /// Modlar listesinin altındaki tek açıklama; yalnız listede başka yazarın (uygulamayla gelen ya da dosyadan eklenen, "*" işaretli) modu varsa. Ekran okuyucu okumaz.
  ///
  /// In tr, this message translates to:
  /// **'* Başka yazarın modu.'**
  String get modStarLegend;

  /// Ekran okuyucu: dosyadan eklenen modun adı (ekranda "*dE"). name: saatteki adı.
  ///
  /// In tr, this message translates to:
  /// **'Dosyadan eklenen mod: {name}'**
  String a11yForeignMode(String name);

  /// Yazar satırının değeri: yazarın adı bilinmiyor (Faz 4: ad gösterilmez).
  ///
  /// In tr, this message translates to:
  /// **'--'**
  String get valueNoAuthor;

  /// Denetim sayfası: bu yazarın modu bu cihazdan daha önce kuruldu.
  ///
  /// In tr, this message translates to:
  /// **'Bu yazarın modunu daha önce kurdun.'**
  String get authorKnown;

  /// Denetim sayfası: yazar bu cihazda ilk kez görülüyor.
  ///
  /// In tr, this message translates to:
  /// **'Yeni yazar. Parmak izini yazarın yayımladığıyla karşılaştır.'**
  String get authorNew;

  /// Denetim sayfası: saatteki ya da daha önce kurulan aynı modun yazarı başka.
  ///
  /// In tr, this message translates to:
  /// **'Dikkat: bu modun yazarı değişmiş.'**
  String get authorChanged;

  /// Denetim sayfası (bilgi): yazarın anahtarı tanıdık ama dosyadaki yazar adı hafızadakinden farklı. oldName: hafızadaki ad, newName: dosyadaki ad (yazarın kendi yazdığı, çevrilmez).
  ///
  /// In tr, this message translates to:
  /// **'Bu yazarın adı değişmiş: {oldName} yerine {newName}.'**
  String authorNameChanged(String oldName, String newName);

  /// Denetim sayfası (uyarı): yazarın anahtarı yeni ama adı (ya da benzeri) hafızada başka bir anahtarla. name: hafızadaki ad (yazarın kendi yazdığı, çevrilmez).
  ///
  /// In tr, this message translates to:
  /// **'Dikkat: {name} adıyla daha önce başka bir parmak izi kurdun.'**
  String authorNameTaken(String name);

  /// Kabul edilmez sayfası: başka yazarın dosyasında yazar adı BLE91 ya da ona benzer; kurulum başlamaz.
  ///
  /// In tr, this message translates to:
  /// **'Bu dosya BLE91 adını kullanıyor; kurulmaz.'**
  String get importReservedName;

  /// Denetim sayfası: dosya saatteki modun yeni sürümü.
  ///
  /// In tr, this message translates to:
  /// **'Saattekinin yeni sürümü; ayarları korunur.'**
  String get importUpdateNote;

  /// Denetim sayfası: altında saatin göstereceği 12 karakterlik parmak izi.
  ///
  /// In tr, this message translates to:
  /// **'Saatte göreceğin parmak izi'**
  String get importWatchFpLabel;

  /// Denetim sayfası: altında 64 onaltılık haneli tam parmak izi.
  ///
  /// In tr, this message translates to:
  /// **'Tam parmak izi'**
  String get importFullFpLabel;

  /// Denetim sayfasında satır adı: modun boyutu.
  ///
  /// In tr, this message translates to:
  /// **'Boyutu'**
  String get rowSize;

  /// Boyut değeri. value: kilobayt, dile göre biçimlenmiş sayı.
  ///
  /// In tr, this message translates to:
  /// **'{value} KB'**
  String valueKilobytes(String value);

  /// Başlık: dosya kurulamaz (bozuk, uyumsuz ya da saatteki bir modla çakışıyor).
  ///
  /// In tr, this message translates to:
  /// **'Kabul\nedilmez.'**
  String get importRejectTitle;

  /// Neden: seçilen dosya mod dosyası değil.
  ///
  /// In tr, this message translates to:
  /// **'Bu bir mod dosyası değil.'**
  String get importBadFile;

  /// Neden: dosyanın imzası, özeti ya da başlığı tutmuyor.
  ///
  /// In tr, this message translates to:
  /// **'Dosya bozuk ya da değiştirilmiş.'**
  String get importBadDamaged;

  /// Neden: dosyanın boyutu tutmuyor ya da saate sığmaz.
  ///
  /// In tr, this message translates to:
  /// **'Dosya bozuk ya da saate sığmayacak kadar büyük.'**
  String get importBadSize;

  /// Neden: mod saatin yazılım sürümü için yazılmamış.
  ///
  /// In tr, this message translates to:
  /// **'Bu mod, saatteki yazılım sürümüyle uyumlu değil.'**
  String get importBadApi;

  /// Neden: dosyadaki yazar anahtarı geçersiz.
  ///
  /// In tr, this message translates to:
  /// **'Dosyanın yazar bilgisi geçersiz.'**
  String get importBadKey;

  /// Neden: dosyanın mod numarası BLE91’in kendi modlarına ayrılmış.
  ///
  /// In tr, this message translates to:
  /// **'Bu dosya BLE91’in kendi modlarından birinin kimlik numarasını kullanıyor; güvenlik için kurulmaz.'**
  String get importBadUid;

  /// Neden: saatte aynı numarayı kullanan başka yazarın modu var.
  ///
  /// In tr, this message translates to:
  /// **'Saatte aynı numarayı kullanan başka bir mod var. Önce onu kaldır.'**
  String get importSameIdOther;

  /// Neden: saatteki mod listesi tutarsız; güvenlik için kurulmaz.
  ///
  /// In tr, this message translates to:
  /// **'Saatteki mod listesi bozuk görünüyor; güvenlik için kurulmaz. Bağlantıyı yenileyip yeniden dene.'**
  String get importListBroken;

  /// Neden: saatte bu sürüm zaten kurulu.
  ///
  /// In tr, this message translates to:
  /// **'Saatte bu sürüm zaten kurulu.'**
  String get importSameVersion;

  /// Saat yazılımı dosyadan mod eklemeyi bilmiyor (dev18 öncesi). Dosya seçici açılmadan gösterilir.
  ///
  /// In tr, this message translates to:
  /// **'Önce saat yazılımını güncelle.'**
  String get importOldFw;

  /// Neden: saat modu başka bir nedenle reddetti.
  ///
  /// In tr, this message translates to:
  /// **'Saat bu modu kabul etmedi. Saattekiler değişmedi.'**
  String get importRefused;

  /// Kurulamayan dosyadan sonra düğme: dosya seçiciyi yeniden açar.
  ///
  /// In tr, this message translates to:
  /// **'Başka dosya seç'**
  String get actionPickOtherFile;

  /// Başlık: saat parmak izini gösteriyor, kullanıcının saatte onaylaması bekleniyor.
  ///
  /// In tr, this message translates to:
  /// **'Saatte\nonayla.'**
  String get importWaitTitle;

  /// Onay beklerken: A kurar, L vazgeçer. Saatin tuş adları (A, L) çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'Saatte parmak izini karşılaştır. Aynıysa A’ya bas, değilse L’ye bas.'**
  String get importWaitBody;

  /// Onay beklerken kalan süre (kısa). seconds: saniye.
  ///
  /// In tr, this message translates to:
  /// **'{seconds} sn'**
  String valueSecondsLeft(int seconds);

  /// Ekran okuyucu: onay için kalan süre. seconds: saniye.
  ///
  /// In tr, this message translates to:
  /// **'Kalan süre: {seconds} saniye'**
  String a11yTimeLeft(int seconds);

  /// Başlık: mod kurulmadı (saatte L, süre doldu ya da saat reddetti).
  ///
  /// In tr, this message translates to:
  /// **'Kurulmadı.'**
  String get importNotInstalledTitle;

  /// Saatte L’ye basıldı ya da 30 saniye doldu.
  ///
  /// In tr, this message translates to:
  /// **'Saatte L’ye bastın ya da süre doldu. Saattekiler değişmedi.'**
  String get importCancelled;

  /// Başlık: saat şu an yeni mod kabul etmiyor.
  ///
  /// In tr, this message translates to:
  /// **'Saat\nmeşgul.'**
  String get importBusyTitle;

  /// Saat meşgul, kalan süre bilinmiyor (eski saat): L ile iptalden sonra 1 dakika.
  ///
  /// In tr, this message translates to:
  /// **'Saatte L\'ye bastığın için saat 1 dakika yeni mod kabul etmez. Bir dakika sonra yeniden dene.'**
  String get importBusy;

  /// Saat meşgul: L ile iptalden sonra kalan süre. seconds: saniye (1-60).
  ///
  /// In tr, this message translates to:
  /// **'Saatte L\'ye bastığın için saat 1 dakika yeni mod kabul etmez. Yaklaşık {seconds} sn sonra yeniden dene.'**
  String importBusySeconds(int seconds);

  /// Saat meşgul: saatte ya da bu uygulamada başka bir kurulum sürüyor.
  ///
  /// In tr, this message translates to:
  /// **'Saatte başka bir mod onay bekliyor ya da kuruluyor. O bitince yeniden dene.'**
  String get importBusyWaiting;

  /// Başlık: kurulum sırasında bağlantı koptu.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı\nkoptu.'**
  String get importLostTitle;

  /// Bağlantı koptuktan sonra: saatte A’ya basılırsa kurulum yine olur.
  ///
  /// In tr, this message translates to:
  /// **'Saatte A’ya basarsan mod yine kurulur. Basmazsan kurulmaz. Sonucu Modlar’da gör.'**
  String get importLostBody;

  /// Bağlantı, saat onay ekranını göstermeden koptu (dosya giderken): mod kurulmadı.
  ///
  /// In tr, this message translates to:
  /// **'Mod kurulmadı. Yeniden bağlanınca tekrar dene.'**
  String get importLostEarlyBody;

  /// Güncelleme bitince modun sayfasının üstündeki onay satırı.
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürüm kuruldu.'**
  String get importUpdated;

  /// Mod kuruldu ama seçilen menüye konamadı; kapalı.
  ///
  /// In tr, this message translates to:
  /// **'Mod kuruldu ama menüye girmedi; şimdilik kapalı. Yeri’nden bir menü seç.'**
  String get importUnplaced;

  /// Dosyadan eklenen modun sayfası: uygulamada ayar sayfası yok.
  ///
  /// In tr, this message translates to:
  /// **'Uygulamada ayarı yok.'**
  String get foreignBody;

  /// Dosyadan eklenen modun sayfasında satır adı: yazarın parmak izi (12 karakter).
  ///
  /// In tr, this message translates to:
  /// **'Parmak izi'**
  String get rowFingerprint;

  /// Dosyadan eklenen modun sayfası, saat yazılımı dev19: ad ve parmak izi saatten okunamıyor.
  ///
  /// In tr, this message translates to:
  /// **'Adı ve parmak izi, saat yazılımı güncellenince görünür.'**
  String get foreignNoInfo19;

  /// Dosyadan eklenen modu saatten kaldırma onayı: dosya telefonda saklanmaz.
  ///
  /// In tr, this message translates to:
  /// **'Mod saatten silinir. Yeniden kurmak için dosyası gerekir.'**
  String get removeForeignBody;

  /// Neden: saatte bu modun daha yeni bir sürümü var (dosya eski).
  ///
  /// In tr, this message translates to:
  /// **'Saatte bu modun daha yeni bir sürümü kurulu.'**
  String get importOlder;

  /// Modlar'da modun sayfası, başlığın hemen altında: Saat (saat yüzü) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Gün, tarih ve saati saniyesiyle gösterir. Telefona bağlandığında saat kendiliğinden düzelir.'**
  String get modSummaryClock;

  /// Modlar'da modun sayfası, başlığın hemen altında: AL (alarm) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Uygulamadan altı alarma kadar kurarsın; günleri, ritmi ve ertelemesi ayrı. Saat başı çan da buradan açılır.'**
  String get modSummaryAlarm;

  /// Modlar'da modun sayfası, başlığın hemen altında: ST (geri sayım ve kronometre) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Kronometreyle süre ve tur tutarsın. Geri sayım, süre bitince öter ve ışığı yakar. İkisi başka yüzdeyken de sürer.'**
  String get modSummaryCountdown;

  /// Modlar'da modun sayfası, başlığın hemen altında: 00 (ekran uykusu) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~200 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Pilin kaç gün kaldığını ve gerilimini gösterir. Pil tasarrufu için ekran uykusu buradan ayarlanır. L\'ye uzun basınca yeni telefon ya da bilgisayar eşleşmeye açılır (bL OPEn).'**
  String get modSummarySleep;

  /// Modlar'da modun sayfası, başlığın hemen altında: WA (kayıp ekranı) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Saat 36 saat telefonuna ya da bilgisayarına bağlanamazsa yazdığın numarayı gösterir; bulan kişi seni arayabilir.'**
  String get modSummaryLost;

  /// Modlar'da modun sayfası, başlığın hemen altında: PL (telefon - laptop) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'A\'ya basınca telefonun çalar, Mac\'te ise Mac kilitlenir. Telefonu geride bırakırsan saat öter; bu uyarıyı L uzun açar.'**
  String get modSummaryFind;

  /// Modlar'da modun sayfası, başlığın hemen altında: 2F (2FA kodları) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'2FA kodlarını saat kendisi üretir ve gösterir, en çok 6 hesap. Gizli anahtar yalnız saatte durur; telefon gerekmez.'**
  String get modSummary2fa;

  /// Modlar'da modun sayfası, başlığın hemen altında: Ht (telefondan istek) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Bir tuşa basınca bağlı telefon ya da Mac bir web adresine istek gönderir, örneğin ışık yakar. Cevap saatte görünür.'**
  String get modSummaryHttp;

  /// Modlar'da modun sayfası, başlığın hemen altında: HA (Home Assistant) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Saatin tuşları ışıkları ve cihazları doğrudan Bluetooth\'la yönetir; şifreli sinyali Home Assistant ya da bir alıcı alır. Telefon gerekmez.'**
  String get modSummaryHa;

  /// Modlar'da modun sayfası, başlığın hemen altında: 8 (karar topu) modunun kısa özeti (ne işe yarar), 1-2 cümle, en çok ~140 karakter.
  ///
  /// In tr, this message translates to:
  /// **'Soruyu içinden sor, A\'ya bas: saat beş cevaptan birini rastgele gösterir. Karar veremediğin anlar için bir oyun.'**
  String get modSummaryBall;

  /// Başka yazarın modunun sayfasında ve denetim sayfasında, başlığın altında: yazar manifestte açıklama (about) yazmamış.
  ///
  /// In tr, this message translates to:
  /// **'Yazar bu mod için açıklama eklememiş.'**
  String get modNoAbout;

  /// Başka yazarın modunun sayfasında ve denetim sayfasında satır adı: yazarın kendi yazdığı adı (bilinmiyorsa değer "--").
  ///
  /// In tr, this message translates to:
  /// **'Yazar adı'**
  String get rowAuthorName;

  /// Başka yazarın modunun sayfasında ve denetim sayfasında satır adı: yazarın GitHub adı (düz yazı, bağlantı değil).
  ///
  /// In tr, this message translates to:
  /// **'GitHub adı'**
  String get rowGithubName;

  /// Başka yazarın modunun sayfasında ve denetim sayfasında satır adı: modun yazarın yazdığı sürümü.
  ///
  /// In tr, this message translates to:
  /// **'Sürüm'**
  String get rowModVersion;

  /// Denetim sayfası, satırların altında: yazar adı doğrulanmaz, güvenilen parmak izidir.
  ///
  /// In tr, this message translates to:
  /// **'Ad yazarın kendi yazdığıdır; doğrulanmaz. Güvenilir olan parmak izidir.'**
  String get authorNameNote;

  /// Denetim sayfası, satırların altında (yalnız GitHub adı varsa): tam parmak izini yazarın GitHub sayfasındakiyle karşılaştır. Uygulama ağa çıkmaz.
  ///
  /// In tr, this message translates to:
  /// **'Tam parmak izini yazarın GitHub sayfasındakiyle karşılaştır.'**
  String get authorGithubNote;

  /// Denetim sayfası (uyarı): yazarın anahtarı tanıdık, dosyadaki yazar adı hafızadakinden farklı ve bu yeni ad (ya da benzeri) hafızada başka bir anahtarla. oldName: bu anahtarın hafızadaki adı, newName: dosyadaki ad (yazarın kendi yazdığı, çevrilmez).
  ///
  /// In tr, this message translates to:
  /// **'Dikkat: bu yazar adını {oldName} yerine {newName} yapmış. Bu adla daha önce başka bir parmak izi kurdun.'**
  String authorNameChangedTaken(String oldName, String newName);

  /// Denetim sayfası: dosyadaki mod bilgisi (manifest) geçersiz; yok sayılır, ad saatteki kısaltmaya döner, kurulum serbest.
  ///
  /// In tr, this message translates to:
  /// **'Dosyadaki mod bilgisi okunamadı, yok sayıldı. Mod yine de kurulabilir.'**
  String get importManifestIgnored;

  /// Başka yazarın modunun sayfasında satır adı: mod nereden geldi (dosya ya da BLE91 güncellemesi).
  ///
  /// In tr, this message translates to:
  /// **'Geldiği yer'**
  String get rowSource;

  /// Geldiği yer satırının değeri: mod kullanıcının seçtiği dosyadan eklendi.
  ///
  /// In tr, this message translates to:
  /// **'Dosya'**
  String get valueSourceFile;

  /// Geldiği yer satırının değeri: mod BLE91 uygulama güncellemesiyle, yazarın kendi imzasıyla geldi.
  ///
  /// In tr, this message translates to:
  /// **'BLE91 güncellemesi'**
  String get valueSourceBundled;

  /// Uygulamayla gelen modun sayfasında satır: uygulama güncellemesi saattekinden yeni bir sürüm getirdi; değer sürüm, dokununca yüklenir ve saatte onaylanır.
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürümü var'**
  String get rowNewerVersion;

  /// Başka yazarın modunun sayfasında grup başlığı: altında yazarın yazdığı tuş satırları (A, L, A uzun, L uzun).
  ///
  /// In tr, this message translates to:
  /// **'Saatte ne yapar'**
  String get modKeysTitle;

  /// Ekran okuyucu: uygulamayla gelen (paket) modun adı (ekranda "*Garaj"). name: modun adı (yazarın kendi yazdığı, çevrilmez).
  ///
  /// In tr, this message translates to:
  /// **'Uygulamayla gelen mod: {name}'**
  String a11yBundledMode(String name);

  /// Başka yazarın modunun sayfasında Yer satırının hemen altındaki satır: ayar sayfasını açar. Görev 8.7b'den beri uygulamada yok (ayarlar modun ilk sayfasında); taslağın i8mod ekranı için duruyor.
  ///
  /// In tr, this message translates to:
  /// **'Ayarları'**
  String get foreignSettingsRow;

  /// Başka yazarın modunun ayar sayfasının başlığı. Görev 8.7b'den beri uygulamada yok (ilk sayfanın başlığı modun adı); taslağın i8ayar ekranları için duruyor.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar.'**
  String get foreignSettingsTitle;

  /// Ayar sayfasında satırların altındaki sabit cümle: değerler saatte şifresiz saklanır ve yalnız bu modun okuyabildiği yerdedir.
  ///
  /// In tr, this message translates to:
  /// **'Bu ayarlar saatte açık durur ve yalnız bu moda gider.'**
  String get foreignSettingsNote;

  /// Ayar sayfasında üstteki paragraf: saat yazmayı şimdilik reddetti (ERR YS BUSY); değişiklik uygulamada bekler, sonra bir kez daha denenir. Satırlar durur.
  ///
  /// In tr, this message translates to:
  /// **'Saat şu an yazmıyor; birazdan yeniden denenecek.'**
  String get foreignSettingsBusy;

  /// Ayar sayfasında üstteki paragraf: saatte bu modun ayar yeri dolu (ERR YS FULL); değişiklik yazılmadı, satırlar saatteki değere döner.
  ///
  /// In tr, this message translates to:
  /// **'Saatte bu modun yeri dolu; ayar yazılamadı.'**
  String get foreignSettingsFull;

  /// Ayarı olan modun ilk sayfası, saat yazılımı 0.2.0-dev21'den eskiyken: üstte yalnız bu cümle; ayar satırları ve not yok, Yeri ve Mod hakkında kalır.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar için önce saat yazılımını güncelle.'**
  String get foreignSettingsOld;

  /// Ayarı olan, saatte kurulu başka yazar modunun ilk sayfasında (Yeri, ayarlar, not) en alttaki satır: modun sayfasını açar (açıklama, yazar, parmak izi, tuşlar, Saatten kaldır).
  ///
  /// In tr, this message translates to:
  /// **'Mod hakkında'**
  String get modAboutRow;

  /// Dosyadan mod eklerken ya da paket modu kurarken, mod saate gönderilirken sayfanın başlığı (ilerleme çubuğuyla). Saatte onay beklenirken importWaitTitle. Saat yazılımı güncellemesinin başlığı updateRunTitle, ayrı.
  ///
  /// In tr, this message translates to:
  /// **'Saate\ngönderiliyor'**
  String get importSendTitle;

  /// importSendTitle'ın altındaki paragraf (yalnız eski saat, çekirdek dev21 ve öncesi: önce gönderim, sonra onay): mod saate gönderiliyor ama henüz kurulmadı; saatte A ile onaylanınca kurulur.
  ///
  /// In tr, this message translates to:
  /// **'Henüz kurulmadı; saatte onaylayınca kurulur.'**
  String get importSendBody;

  /// importSendTitle'ın altındaki paragraf (çekirdek dev22 ve sonrası: önce saatte onay, sonra gönderim): kullanıcı saatte A'ya bastı, veri şimdi gidiyor; gönderim bitince mod kurulur.
  ///
  /// In tr, this message translates to:
  /// **'Saatte onayladın. Gönderim bitince mod kurulur.'**
  String get importSendBodyApproved;

  /// importLostTitle'ın altındaki paragraf (çekirdek dev22): saatte A'ya basılmıştı ve veri bitmişti, sonra bağlantı koptu ya da saatin cevabı gelmedi; saat modu kurmuş olabilir.
  ///
  /// In tr, this message translates to:
  /// **'Gönderim bitmişti; mod kurulmuş olabilir. Sonucu Modlar’da gör.'**
  String get importLostSentBody;

  /// Ayarlar listesinde satır (dil satırının altında): saatin L ışığının süresi ve rengi; dokununca Saatin ışığı sayfası açılır. Çekirdek dev22 ve sonrası.
  ///
  /// In tr, this message translates to:
  /// **'Saatin ışığı'**
  String get rowWatchLight;

  /// Saatin ışığı sayfasının başlığı.
  ///
  /// In tr, this message translates to:
  /// **'Işık.'**
  String get lightTitle;

  /// Saatin ışığı sayfasının paragrafı: L’ye basınca ışık seçilen sürede ve renkte yanar (geri sayım bitişi ve modların ışığı da bu rengi kullanır). Saatin tuş adı (L) çevrilmez.
  ///
  /// In tr, this message translates to:
  /// **'L’ye basınca saatin ışığı bu sürede ve bu renkte yanar. Sürekli yanması için M basılıyken L’ye bas; aynı hareket söndürür.'**
  String get lightBody;

  /// Saatin ışığı sayfasında süre seçimi (1, 2, 3, 5 sn; değerler valueSecondsLeft ile).
  ///
  /// In tr, this message translates to:
  /// **'Süre'**
  String get rowLightDuration;

  /// Saatin ışığı sayfasında renk grubunun başlığı; altında yedi renk satırı (color*).
  ///
  /// In tr, this message translates to:
  /// **'Renk'**
  String get rowLightColor;

  /// Ayarlar listesindeki Saatin ışığı satırının değeri: süre ve renk. seconds: saniye (1, 2, 3, 5); color: renk adı (colorGreen … colorWhite).
  ///
  /// In tr, this message translates to:
  /// **'{seconds} sn, {color}'**
  String valueLight(int seconds, String color);

  /// Saat yazılımı dev22'den eskiyse Saatin ışığı sayfasındaki tek cümle: ışık ayarı için önce saat yazılımı güncellenmeli.
  ///
  /// In tr, this message translates to:
  /// **'Işık ayarı için önce saat yazılımını güncelle.'**
  String get lightOld;

  /// Saatin ışığı rengi: yeşil (sıra 0).
  ///
  /// In tr, this message translates to:
  /// **'Yeşil'**
  String get colorGreen;

  /// Saatin ışığı rengi: mavi (sıra 1).
  ///
  /// In tr, this message translates to:
  /// **'Mavi'**
  String get colorBlue;

  /// Saatin ışığı rengi: kırmızı (sıra 2).
  ///
  /// In tr, this message translates to:
  /// **'Kırmızı'**
  String get colorRed;

  /// Saatin ışığı rengi: sarı (sıra 3; kırmızı ve yeşil birlikte).
  ///
  /// In tr, this message translates to:
  /// **'Sarı'**
  String get colorYellow;

  /// Saatin ışığı rengi: turkuaz (sıra 4; yeşil ve mavi birlikte).
  ///
  /// In tr, this message translates to:
  /// **'Turkuaz'**
  String get colorCyan;

  /// Saatin ışığı rengi: mor (sıra 5; kırmızı ve mavi birlikte).
  ///
  /// In tr, this message translates to:
  /// **'Mor'**
  String get colorPurple;

  /// Saatin ışığı rengi: beyaz (sıra 6; üç renk birlikte). Varsayılan: bugünkü saatin L ışığı.
  ///
  /// In tr, this message translates to:
  /// **'Beyaz'**
  String get colorWhite;

  /// Satır değeri: uygulamanın yeni sürümü.
  ///
  /// In tr, this message translates to:
  /// **'uygulama {version}'**
  String valueAppUpdate(String version);

  /// Düğme: uygulamanın yeni sürümü sayfasını açar.
  ///
  /// In tr, this message translates to:
  /// **'Uygulamayı güncelle'**
  String get actionUpdateApp;

  /// Düğme, beklerken: GitHub'daki son yayına bakılıyor.
  ///
  /// In tr, this message translates to:
  /// **'Kontrol ediliyor'**
  String get statusChecking;

  /// Sürümler sayfasında tek cümle: yayın bilgisi okunamadı.
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürüm bilgisi alınamadı. İnternet bağlantına bak.'**
  String get appCheckFail;

  /// Android: yeni sürüm sayfası.
  ///
  /// In tr, this message translates to:
  /// **'Yeni uygulama GitHub\'dan iner ({size} MB) ve kurulmadan önce doğrulanır. Yeni saat yazılımı varsa onun içindedir.'**
  String appUpdateBody(String size);

  /// Mac: yeni sürüm sayfası.
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürümü indirme sayfasından indir, uygulamadan çık ve eskisinin yerine koy. Ayarların korunur.'**
  String get appUpdateMacBody;

  /// iPhone: yeni sürüm sayfası; düğme yok.
  ///
  /// In tr, this message translates to:
  /// **'iPhone sürümü bilgisayardan kurulur. Kaynak kodu bilgisayarda güncelle ve uygulamayı yeniden kur.'**
  String get appUpdateIosBody;

  /// Düğme.
  ///
  /// In tr, this message translates to:
  /// **'İndir'**
  String get actionDownload;

  /// Düğme (Mac): yayın sayfasını tarayıcıda açar.
  ///
  /// In tr, this message translates to:
  /// **'İndirme sayfasını aç'**
  String get actionOpenDownloads;

  /// Başlık: yeni uygulama iniyor.
  ///
  /// In tr, this message translates to:
  /// **'İndiriliyor'**
  String get appDownTitle;

  /// İndirme sayfası.
  ///
  /// In tr, this message translates to:
  /// **'Bitene kadar uygulama açık kalsın.'**
  String get appDownBody;

  /// Başlık: yeni uygulama indi ve doğrulandı.
  ///
  /// In tr, this message translates to:
  /// **'İndirildi.'**
  String get appInstTitle;

  /// Android'in kurulum onayından önce.
  ///
  /// In tr, this message translates to:
  /// **'Android onayını ister. İlk seferde BLE91\'in uygulama kurmasına izin vermen gerekir. Kurulumda uygulama kapanır. Kendiliğinden açılmazsa sen aç. Ayarların korunur.'**
  String get appInstBody;

  /// Düğme: Android'in kurulum onayını açar.
  ///
  /// In tr, this message translates to:
  /// **'Uygulamayı kur'**
  String get actionInstallApp;

  /// Uygulama güncellemesi: indirme bitmedi.
  ///
  /// In tr, this message translates to:
  /// **'İndirme bitmedi. İnternet bağlantına bak ve yeniden dene.'**
  String get appFailNet;

  /// Uygulama güncellemesi: dosya doğrulanamadı.
  ///
  /// In tr, this message translates to:
  /// **'İndirilen dosya doğrulanamadı ve silindi. Hiçbir şey kurulmadı.'**
  String get appFailFile;

  /// Uygulama güncellemesi: telefonda yer yok.
  ///
  /// In tr, this message translates to:
  /// **'Telefonda yeterli yer yok. Yer aç ve yeniden dene.'**
  String get appFailSpace;

  /// Uygulama güncellemesi: Android kurmadı.
  ///
  /// In tr, this message translates to:
  /// **'Android bu dosyayı kurmadı. Uygulaman değişmedi.'**
  String get appFailInstall;

  /// Düğme ve satır: Ollee uygulamasının Play Store sayfasını açar.
  ///
  /// In tr, this message translates to:
  /// **'Play Store\'da aç'**
  String get actionOpenStore;

  /// Başlık: saat silinmeden önce Ollee yazılımının kopyası alınamadı.
  ///
  /// In tr, this message translates to:
  /// **'Dönüş\nhazır değil.'**
  String get pairNoCopyTitle;

  /// Telefonda Ollee uygulaması yok; saat daha silinmedi.
  ///
  /// In tr, this message translates to:
  /// **'Saat daha silinmedi. Ollee\'ye geri dönebilmek için önce Ollee uygulamasını bu telefona kur. BLE91 oradan bir kopya alır; uygulamayı açman gerekmez.'**
  String get pairNoCopyBody;

  /// Ollee uygulaması kurulu ama okunamadı; saat daha silinmedi.
  ///
  /// In tr, this message translates to:
  /// **'Saat daha silinmedi. Ollee uygulaması okunamadı, bu yüzden dönüş kopyası alınamadı.'**
  String get pairNoCopyFail;

  /// Ollee uygulamasındaki yazılım başka sürüm; saat daha silinmedi.
  ///
  /// In tr, this message translates to:
  /// **'Saat daha silinmedi. Ollee uygulamasındaki yazılım, BLE91\'in tanıdığından farklı bir sürüm; kopya alınamadı. Kurarsan geri dönüş BLE91 ile değil, saat {chip} yazarken Ollee uygulamasıyla yapılır.'**
  String pairNoCopyOther(String chip);

  /// Altı çizili bağlantı: dönüş kopyası olmadan silme onayına geçer.
  ///
  /// In tr, this message translates to:
  /// **'Kopyasız devam et'**
  String get pairNoCopyGoOn;

  /// Silme onayında ikinci cümle: dönüş kopyası bu cihazda hazır.
  ///
  /// In tr, this message translates to:
  /// **'Ollee\'ye geri dönüş kopyası hazır.'**
  String get pairCopyReady;

  /// Silme onayında ikinci cümle: kullanıcı kopyasız devam etti (Android).
  ///
  /// In tr, this message translates to:
  /// **'Geri dönüş kopyası yok.'**
  String get pairCopyNone;

  /// Silme onayında ikinci cümle: Mac ve iPhone.
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazdan Ollee\'ye geri dönülemez. Bunun için Android telefon ve Ollee uygulaması gerekir.'**
  String get pairCopyOtherDevice;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['de', 'en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

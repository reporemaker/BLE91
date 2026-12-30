// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get tabWatch => 'Uhr';

  @override
  String get tabFaces => 'Anzeigen';

  @override
  String get tabSettings => 'Einstellungen';

  @override
  String get commonOn => 'An';

  @override
  String get commonOff => 'Aus';

  @override
  String get valueOn => 'an';

  @override
  String get valueOff => 'aus';

  @override
  String get commonCancel => 'Abbrechen';

  @override
  String get commonContinue => 'Weiter';

  @override
  String get actionSearchAgain => 'Erneut suchen';

  @override
  String get actionRetry => 'Erneut versuchen';

  @override
  String get actionStartOver => 'Von vorn beginnen';

  @override
  String get actionWriteToWatch => 'Auf die Uhr schreiben';

  @override
  String get actionInstallSoftware => 'Software installieren';

  @override
  String get actionOpenSettings => 'Einstellungen öffnen';

  @override
  String get statusWriting => 'Wird geschrieben';

  @override
  String valueToday(String time) {
    return 'heute $time';
  }

  @override
  String valueYesterday(String time) {
    return 'gestern $time';
  }

  @override
  String valueDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days Tage', one: '$days Tag');
    return '$_temp0';
  }

  @override
  String valueBattery(String percent, int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days Tage', one: '$days Tag');
    return '$percent, $_temp0';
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
  String get valueNone => 'keine';

  @override
  String get valueWorking => 'funktioniert';

  @override
  String get searchTitle => 'Suche';

  @override
  String get lostTitle => 'Keine\nUhr.';

  @override
  String get a11yWatchConnected => 'Uhr verbunden';

  @override
  String get a11yWatchNotConnected => 'Uhr nicht verbunden';

  @override
  String a11yDecrease(String label) {
    return '$label: verringern';
  }

  @override
  String a11yIncrease(String label) {
    return '$label: erhöhen';
  }

  @override
  String get a11ySaved => 'Auf der Uhr gespeichert.';

  @override
  String get a11yTabs => 'Bereiche';

  @override
  String get pairIdleTitle => 'Uhr\nkoppeln';

  @override
  String get pairIdleBody => 'Stell die Uhr genau, sieh den Batteriestand, aktualisiere die Software. Kein Konto nötig.';

  @override
  String get pairIdleAction => 'Uhr suchen';

  @override
  String get pairDeniedTitle => 'Kein\nZugriff.';

  @override
  String get pairDeniedBody => 'Um die Uhr zu finden, braucht die App Zugriff auf Bluetooth.';

  @override
  String get btOffTitle => 'Bluetooth';

  @override
  String get pairBtOffBody => 'Bluetooth ist auf deinem Telefon aus. Schalte es ein, dann startet die Suche von selbst.';

  @override
  String get pairSearchBody => 'Halte die Uhr neben dein Telefon.';

  @override
  String get pairFoundTitle => 'Gefunden.';

  @override
  String get deviceNear => 'ganz nah';

  @override
  String get deviceFar => 'etwas weiter weg';

  @override
  String get pairPickTitle => 'Welche?';

  @override
  String get pairAllow1Title => 'Wechsle\nzu 00.';

  @override
  String pairAllow1Body(String chip) {
    return 'Drück die Taste unten links an der Uhr, bis $chip erscheint.';
  }

  @override
  String get pairAllow1Action => '00 ist zu sehen';

  @override
  String get pairAllow2Title => 'Gedrückt\nhalten.';

  @override
  String pairAllow2Body(String chip) {
    return 'Halte die Taste oben links 2 Sekunden lang. Auf dem Display steht $chip.';
  }

  @override
  String get pairAllow2Action => 'bL OPEn ist zu sehen';

  @override
  String get pairAllow2NoWindow => 'bL OPEn erscheint nicht';

  @override
  String get pairCodeTitle => 'Code\neintippen.';

  @override
  String get pairCodeBody => 'Auf der Uhr steht ein 6-stelliger Code. Tipp ihn hier ein. Die App zeigt den Code nie an, sie prüft ihn nur.';

  @override
  String get pairEnterCodeHint => '6-stelliger Code von der Uhr';

  @override
  String get pairConfirmAction => 'Bestätigen';

  @override
  String get pairConnectTitle => 'Verbinde';

  @override
  String get pairConnectBody => 'Die Uhr bereitet den Code vor. Halte sie in der Nähe.';

  @override
  String get pairWindowTitle => 'Kopplung\nzu.';

  @override
  String pairWindowHint(String chip) {
    return 'Halte an der Uhr auf der Anzeige 00 die Taste L gedrückt. Steht dort $chip, folgt der Code.';
  }

  @override
  String get pairPressAOnWatch => 'Richtig.\nA drücken.';

  @override
  String pairPressABody(String chip) {
    return 'Drück A, die Taste rechts an der Uhr. Nach der Kopplung zeigt die Uhr 2 Sekunden lang $chip.';
  }

  @override
  String get pairCodeWrongTitle => 'Falscher\nCode.';

  @override
  String get pairCodeWrongBody =>
      'Der Versuch ist vorbei: Die App hat getrennt, die Uhr hat die Kopplung geschlossen. Ist sie noch offen, drück M an der Uhr. Für einen neuen Versuch halte wieder L gedrückt.';

  @override
  String get pairRetryAction => 'Erneut versuchen';

  @override
  String get pairAbortTitle => 'Nicht\ngekoppelt.';

  @override
  String get pairAbortBody => 'Drück M an der Uhr und bestätige den Code dort nicht.';

  @override
  String get pairWhyWindow => 'An der Uhr wurde die Kopplung nicht innerhalb von 2 Minuten geöffnet.';

  @override
  String get pairWhyPress => 'A wurde nicht innerhalb von 1 Minute gedrückt.';

  @override
  String get pairWhyRejected => 'Die Uhr hat den Versuch abgelehnt, oder ihre Antwort stimmte nicht.';

  @override
  String get pairWhyConnection => 'Die Verbindung zur Uhr kam nicht zustande oder brach ab.';

  @override
  String pairWhyStore(String chip) {
    return 'Die Kopplung ließ sich auf diesem Gerät nicht speichern, die Uhr hat sie aber vielleicht gespeichert. Zum Löschen halte auf der Anzeige 00 die Taste A gedrückt und bestätige $chip mit A; die Uhr vergisst alle Geräte.';
  }

  @override
  String get pairMaybeOldKernel => 'Vielleicht alte Software auf der Uhr';

  @override
  String get pairOldTitle => 'Alte\nSoftware.';

  @override
  String pairOldBody(String chip) {
    return 'Die Software der Uhr ist älter als diese App und kennt die neue Kopplung nicht. Halte L und A 5 Sekunden zusammen gedrückt; steht dort $chip, installiere die Software von hier.';
  }

  @override
  String get pairOldAction => 'bOOt erscheint';

  @override
  String get pairPairedTitle => 'Gekoppelt.';

  @override
  String get pairPairedBody => 'Die Uhr kennt dieses Gerät jetzt. Die Verbindung wird neu aufgebaut; das kann ein paar Sekunden dauern.';

  @override
  String get pairUnknownTitle => 'Neu\nkoppeln.';

  @override
  String get pairUnknownBody => 'Die Uhr wurde zurückgesetzt oder hat dieses Gerät vergessen. Kopple sie neu.';

  @override
  String get pairAuthFailBody =>
      'Die Uhr hat den Schlüssel dieses Geräts nicht angenommen: Die Einträge auf beiden Seiten passen nicht zusammen. Kopple sie neu.';

  @override
  String get pairAgainAction => 'Koppeln';

  @override
  String get otherWatchTitle => 'Andere\nUhr.';

  @override
  String get otherWatchBody =>
      'Die gefundene BLE91-Uhr ist nicht die, mit der dieses Gerät gekoppelt ist. Bring deine eigene Uhr in die Nähe. Um diese Uhr zu nutzen, vergiss zuerst die Uhr in den Einstellungen.';

  @override
  String bleFaultPeerRemoved(int code) {
    return 'Dieses Gerät kennt noch eine alte Bluetooth-Kopplung mit der Uhr, die Uhr hat sie aber gelöscht (Code $code). Entferne die Uhr in den Bluetooth-Einstellungen dieses Geräts und versuch es erneut.';
  }

  @override
  String bleFaultTimeout(int code) {
    return 'Die Uhr hat nicht rechtzeitig geantwortet (Code $code). Bring sie näher.';
  }

  @override
  String bleFaultAuth(int code) {
    return 'Die Bluetooth-Verschlüsselung kam nicht zustande (Code $code). Dieses Gerät kennt vielleicht noch eine alte Kopplung; entferne die Uhr in den Bluetooth-Einstellungen.';
  }

  @override
  String bleFaultRefused(int code) {
    return 'Bluetooth hat die Verbindung abgelehnt (Code $code). Schalte Bluetooth aus und wieder ein, dann versuch es erneut.';
  }

  @override
  String bleFaultOther(int code) {
    return 'Bluetooth hat die Verbindung nicht aufgebaut (Code $code).';
  }

  @override
  String get pairSyncTitle => 'Letzter\nSchritt';

  @override
  String get pairSyncBody => 'Uhrzeit wird gestellt, Batterie wird gelesen.';

  @override
  String get pairDoneTitle => 'Gekoppelt.';

  @override
  String pairDoneBody(String percent, int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days Tage', one: '$days Tag');
    return 'Die Uhrzeit ist gestellt. Batterie $percent, reicht noch etwa $_temp0.';
  }

  @override
  String get pairDoneBodyNoBattery => 'Die Uhrzeit ist gestellt.';

  @override
  String pairLostBody(String chip) {
    return 'Klopf 3-mal mit dem Finger auf das Uhrglas. Wenn $chip erscheint, such erneut.';
  }

  @override
  String get pairLostMaybeBusy => 'Vielleicht mit einem anderen Gerät verbunden';

  @override
  String get pairBusyTitle => 'Uhr\nbelegt.';

  @override
  String get pairBusyBody => 'Die Uhr verbindet sich immer nur mit einem Gerät. Schalte Bluetooth am anderen Gerät aus.';

  @override
  String get pairNoWindowTitle => 'Erst\n00.';

  @override
  String pairNoWindowBody(String chip) {
    return 'Jeder Druck auf die Taste unten links wechselt die Anzeige. Bleib bei $chip stehen und halte dann die Taste oben links gedrückt.';
  }

  @override
  String get pairNoWindowBoot => 'Auf dem Display steht bOOt';

  @override
  String get pairBootBody => 'Die Uhr wartet auf Software. Du kannst sie hier ohne Kopplung installieren.';

  @override
  String get pairStockTitle => 'Ollee-\nSoftware.';

  @override
  String get pairStockBody =>
      'Auf dieser Uhr läuft die eigene Software von Ollee. Die Software von BLE91 lässt sich installieren. Zuerst wird die Platine geprüft; an der Uhr ändert sich noch nichts.';

  @override
  String get pairStockAction => 'Platine prüfen';

  @override
  String get pairStockCheckTitle => 'Wird\ngeprüft.';

  @override
  String get pairStockCheckBody => 'Die Version der Platine wird gelesen. Halte die Uhr neben das Telefon.';

  @override
  String get pairStockConfirmTitle => 'Löschen?';

  @override
  String pairStockConfirmBody(String board) {
    return 'Platine $board: BLE91 lässt sich installieren. Die Software von Ollee und alle Einstellungen auf der Uhr werden gelöscht.';
  }

  @override
  String get pairStockConfirmAction => 'Löschen und installieren';

  @override
  String get pairStockWrongTitle => 'Falsche\nPlatine.';

  @override
  String pairStockWrongBody(String board, String supported) {
    return 'Diese Platine hat die Version $board. BLE91 wurde nur auf $supported ausprobiert. Es wurde nichts installiert.';
  }

  @override
  String get pairStockInstallTitle => 'Wird\ninstalliert.';

  @override
  String pairStockInstallBody(String percent) {
    return 'Installiert: $percent. Halte die Uhr neben das Telefon und lass die App offen.';
  }

  @override
  String get pairStockFailTitle => 'Nicht\ngeklappt.';

  @override
  String get pairStockFailBody => 'Die Uhr ist unverändert. Prüfe, dass sie mit keinem anderen Telefon verbunden ist, und versuche es erneut.';

  @override
  String a11yStepNow(int step, String name) {
    return 'Schritt $step von 4: $name';
  }

  @override
  String get a11yStepFind => 'Uhr suchen';

  @override
  String get a11yStepPrepare => 'Uhr vorbereiten';

  @override
  String get a11yStepCode => 'Code eingeben';

  @override
  String get a11yStepSet => 'Uhrzeit stellen';

  @override
  String get a11yStepsAllDone => 'Alle vier Schritte erledigt.';

  @override
  String a11yStepsDone(int done) {
    return '$done von 4 Schritten erledigt.';
  }

  @override
  String get a11yStepsNone => 'Noch nicht begonnen.';

  @override
  String get homeConnectedTitle => 'Verbunden.';

  @override
  String get rowTimeSync => 'Zeitabgleich';

  @override
  String get rowBattery => 'Batterie';

  @override
  String get rowLostScreen => 'Verloren-Modus';

  @override
  String get valueNoNumber => 'keine Nummer';

  @override
  String get valueNumberSaved => 'Nummer gespeichert';

  @override
  String get homeAddNumberAction => 'Nummer für Verloren-Modus';

  @override
  String actionInstallVersion(String version) {
    return '$version installieren';
  }

  @override
  String get homeLowTitle => 'Batterie\nschwach.';

  @override
  String homeLowBody(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Noch etwa $days Tage.',
      one: 'Noch etwa $days Tag.',
      zero: 'Weniger als ein Tag übrig.',
    );
    return '$_temp0 Die Uhr braucht eine CR2016-Batterie.';
  }

  @override
  String get homeSearchBody => 'Ist die Uhr in der Nähe, verbindet sie sich in wenigen Sekunden.';

  @override
  String get homeOffTitle => 'Getrennt.';

  @override
  String get rowLastConnection => 'Letzte Verbindung';

  @override
  String get rowBatteryLastRead => 'Batterie, zuletzt gelesen';

  @override
  String get rowNotConnecting => 'Keine Verbindung?';

  @override
  String homeHelpBody(String chip) {
    return 'Ist die Uhr bei dir, klopf 3-mal auf ihr Glas. Wenn $chip erscheint, such erneut. 5-mal Klopfen schaltet Bluetooth aus.';
  }

  @override
  String get homeBtOffBody => 'Bluetooth ist auf deinem Telefon aus. Schalte es ein, dann verbindet sich die Uhr von selbst.';

  @override
  String get homeBootBody => 'Die Uhr wartet auf Software. Die neueste Version liegt auf deinem Telefon bereit.';

  @override
  String get syncTitle => 'Synchron.';

  @override
  String syncBody(String when) {
    return 'Die Uhr wird bei jeder Verbindung auf die Zeit deines Telefons gestellt. Zuletzt gestellt: $when.';
  }

  @override
  String get syncAction => 'Jetzt stellen';

  @override
  String get batteryBody =>
      'Eine Schätzung. Die restlichen Tage ergeben sich aus dem Verbrauch der letzten 4 Tage; die Uhr korrigiert den Wert, wenn die erste Batterie leer ist.';

  @override
  String get rowCharge => 'Füllstand';

  @override
  String get rowVoltage => 'Spannung';

  @override
  String get rowAverageDraw => 'Mittlerer Verbrauch';

  @override
  String get upToDateTitle => 'Uhr ist aktuell.';

  @override
  String get rowLastCheck => 'Letzte Prüfung';

  @override
  String get actionCheckAgain => 'Erneut prüfen';

  @override
  String get aboutWatchOkTitle => 'Intakt.';

  @override
  String get aboutWatchBadTitle => 'Defekt.';

  @override
  String get rowBoard => 'Platinenversion';

  @override
  String get rowCrystal => 'Quarz';

  @override
  String get rowCrashes => 'Abstürze';

  @override
  String get rowStorage => 'Speicher';

  @override
  String valueBytesUsed(int bytes) {
    String _temp0 = intl.Intl.pluralLogic(bytes, locale: localeName, other: '$bytes Bytes belegt', one: '$bytes Byte belegt');
    return '$_temp0';
  }

  @override
  String get rowKnock => 'Klopferkennung';

  @override
  String updateReadyTitle(String version) {
    return '$version\nist bereit.';
  }

  @override
  String get updateReadyBody => 'Während der Installation ist die Uhr 2 Minuten nicht nutzbar. Deine Einstellungen bleiben erhalten.';

  @override
  String get updateRunTitle => 'Lädt';

  @override
  String updateRunBody(String chip) {
    return 'Halte die Uhr neben dein Telefon. Bis zum Ende steht auf der Uhr $chip.';
  }

  @override
  String get updateDoneTitle => 'Installiert.';

  @override
  String updateDoneBody(String version) {
    return 'Die Uhr ist mit $version neu gestartet. Deine Einstellungen sind erhalten.';
  }

  @override
  String get updateFailTitle => 'Nicht\nfertig.';

  @override
  String updateFailBody(String chip) {
    return 'Die Uhr ist nicht beschädigt; sie wartet in der Anzeige $chip. Bring sie neben dein Telefon, dann wird die Software neu installiert.';
  }

  @override
  String restoreHalfwayBody(String chip) {
    return 'Die Uhr ist nicht beschädigt; sie wartet in der Anzeige $chip. Bring sie neben dein Telefon, dann wird die Software von Ollee neu installiert.';
  }

  @override
  String get restoreHalfwayAction => 'Ollee-Software installieren';

  @override
  String get restoreHalfwayBle91 => 'BLE91 installieren';

  @override
  String get actionInstallAgain => 'Erneut installieren';

  @override
  String get facesBody => 'Mit kurzem Druck auf die Taste unten links wechselt die Uhr in dieser Reihenfolge.';

  @override
  String get faceClock => 'Uhrzeit';

  @override
  String get faceAlarm => 'Wecker';

  @override
  String get faceCountdown => 'Countdown';

  @override
  String get faceSleep => 'Displayruhe';

  @override
  String get faceInfo => 'Info';

  @override
  String get format24 => '24 Stunden';

  @override
  String get format12 => '12 Stunden';

  @override
  String get rowFormat => 'Format';

  @override
  String get langTurkish => 'Türkisch';

  @override
  String get langEnglish => 'Englisch';

  @override
  String get langGerman => 'Deutsch';

  @override
  String get alarmOffTitle => 'Aus.';

  @override
  String rowAlarmWithTime(String time) {
    return 'Wecker, $time';
  }

  @override
  String get rowChime => 'Stundensignal';

  @override
  String get actionChangeAlarmTime => 'Weckzeit ändern';

  @override
  String get a11yAlarmTime => 'Weckzeit';

  @override
  String get a11yCountdownTime => 'Countdown-Dauer';

  @override
  String get unitHour => 'Stunden';

  @override
  String get unitMinute => 'Minuten';

  @override
  String get unitSecond => 'Sekunden';

  @override
  String get countdownBody => 'Die Dauer des Countdowns. Die Stoppuhr hat keine Einstellungen.';

  @override
  String get sleepOff => 'Aus';

  @override
  String get sleepNight => 'Nachts';

  @override
  String get sleepAlways => 'Immer';

  @override
  String get sleepOffTitle => 'Aus.';

  @override
  String get sleepNightTitle => 'Nachts.';

  @override
  String get sleepAlwaysTitle => 'Immer.';

  @override
  String get valueSleepOff => 'aus';

  @override
  String get valueSleepNight => 'nachts';

  @override
  String get valueSleepAlways => 'immer';

  @override
  String get sleepOffBody => 'Das Display geht nie aus.';

  @override
  String get sleepNightBody => 'Zwischen 23:00 und 07:00 geht das Display aus, wenn keine Taste gedrückt wird.';

  @override
  String get sleepAlwaysBody => 'Das Display geht Tag und Nacht aus, wenn keine Taste gedrückt wird.';

  @override
  String get rowSleepDelay => 'Dauer (s)';

  @override
  String get writeFailedInline => 'Nicht gespeichert. Die Uhr hat nicht geantwortet.';

  @override
  String get lostNoneTitle => 'Keine\nNummer.';

  @override
  String lostBody(String after) {
    return 'Wenn an: Erreicht die Uhr $after lang weder dein Telefon noch deinen Computer, öffnet sich der Verloren-Modus von selbst und zeigt diese Nummer. Beim erneuten Verbinden schließt er sich. Zeit mit ausgeschaltetem Bluetooth der Uhr zählt nicht; startet die Uhr neu (Batteriewechsel, Update), beginnen die $after von vorn.';
  }

  @override
  String get actionAddNumber => 'Nummer eingeben';

  @override
  String get lostSavedTitle => 'Gespeichert.';

  @override
  String get rowNumber => 'Nummer';

  @override
  String get actionChangeNumber => 'Nummer ändern';

  @override
  String get numberTitle => 'Nummer?';

  @override
  String get numberHint => 'Nur Ziffern, + und Leerzeichen.';

  @override
  String get a11yLostNumber => 'Nummer für den Verloren-Modus';

  @override
  String offBody(String when) {
    return 'Uhr nicht verbunden. Zuletzt gelesen: $when.';
  }

  @override
  String get writeFailTitle => 'Fehler.';

  @override
  String get writeFailBody => 'Die Uhr hat nicht geantwortet. Die Einstellung ist unverändert.';

  @override
  String get oldFwTitle => 'Software\nveraltet.';

  @override
  String get oldFwBody =>
      'Die Software auf der Uhr übernimmt diese Einstellung nicht vom Telefon. Ändere sie mit den Tasten der Uhr oder aktualisiere die Software.';

  @override
  String get actionUpdateSoftware => 'Software aktualisieren';

  @override
  String get rowBackground => 'Hintergrundverbindung';

  @override
  String get rowUpdateCheck => 'Update-Prüfung';

  @override
  String get rowNotifications => 'Benachrichtigungen';

  @override
  String valueCountOn(int count) {
    return '$count an';
  }

  @override
  String get rowAboutApp => 'Über die App';

  @override
  String get rowDeveloper => 'Entwickler';

  @override
  String get rowWebsite => 'Website';

  @override
  String get rowGithub => 'GitHub';

  @override
  String get actionForgetWatch => 'Uhr vergessen';

  @override
  String notifCountTitle(int count) {
    return '$count an.';
  }

  @override
  String get notifNoneTitle => 'Alle aus.';

  @override
  String get notifLow => 'Batterie schwach';

  @override
  String get notifNew => 'Neue Software';

  @override
  String get notifLost => 'Uhr verloren';

  @override
  String get valueCheckOff => 'Update-Prüfung aus';

  @override
  String get aboutAppTitle => 'BLE91.';

  @override
  String get aboutAppBody =>
      'BLE91 ist Uhrsoftware und App für die Ollee-Watch-One-Platine in der F-91W. Der Kern baut auf dem Open-Source-Projekt ollee-mip (MIT) auf. Kein Konto, kein Server, kein Tracking. Einmal am Tag sucht die App auf GitHub nach einer neuen Version; das lässt sich unter Einstellungen, Verbindung ausschalten. Danke an Gregor Simeonov (Ollee) für die Platine und an ollee-mip (Gyle Bugaoan) für die Grundlage des Kerns.';

  @override
  String get rowFirmwareLicence => 'Lizenz der Uhr-Software';

  @override
  String get rowLinkLog => 'Verbindungsprotokoll';

  @override
  String get rowLicences => 'Open-Source-Lizenzen';

  @override
  String get linkLogTitle => 'Protokoll.';

  @override
  String get linkLogBody =>
      'Ereignisse der Verbindung zur Uhr werden in eine Datei auf diesem Gerät geschrieben. Wenn etwas schiefgeht, schick die Datei. Codes und Schlüssel werden nie geschrieben.';

  @override
  String get linkLogEmpty => 'Noch nichts.';

  @override
  String get actionShare => 'Teilen';

  @override
  String get actionShowInFinder => 'Im Finder zeigen';

  @override
  String get forgetTitle => 'Uhr\nvergessen?';

  @override
  String get forgetBody =>
      'Dieses Gerät vergisst die Uhr, und die Uhr löscht dieses Gerät. Die Einstellungen auf der Uhr bleiben. Um wieder zu verbinden, koppelst du sie von vorn.';

  @override
  String get forgetNoteTitle => 'Die Uhr\nweiß es.';

  @override
  String forgetNoteBody(String chip) {
    return 'Die Uhr war nicht erreichbar und behält den Eintrag dieses Geräts. Zum Löschen halte auf der Anzeige 00 die Taste A gedrückt und bestätige $chip mit A; die Uhr vergisst alle Geräte. Wenn du fortfährst, vergisst dieses Gerät die Uhr.';
  }

  @override
  String get forgetBusy => 'Wird gelöscht';

  @override
  String get a11yBackEdit => 'Bearbeiten';

  @override
  String get restoreRow => 'Zur Ollee-Software zurück';

  @override
  String get restoreTitle => 'Zur Ollee-Software zurück?';

  @override
  String get restoreBody =>
      'Die Uhr kehrt zur eigenen Software von Ollee zurück. BLE91, die Modi und alle Einstellungen auf der Uhr werden gelöscht; diese App kann sich nicht mehr mit ihr verbinden. Für BLE91 richtest du die Uhr mit dieser App neu ein.';

  @override
  String get restoreNeedFile =>
      'Von diesem Gerät aus geht das nicht. Installiere BLE91 und die Ollee-App auf einem Android-Telefon, kopple die Uhr dort und öffne diese Seite.';

  @override
  String get restoreFileRow => 'Rückkehrdatei';

  @override
  String get restoreReady => 'Bereit';

  @override
  String get restoreMissing => 'Auswählen';

  @override
  String get restoreAction => 'Zur Ollee-Software zurück';

  @override
  String get restoreDoneTitle => 'Die Uhr läuft mit der Ollee-Software';

  @override
  String get restoreDoneBody =>
      'Die Software von Ollee ist installiert. Wenn du fortfährst, vergisst diese App die Uhr; du kannst sie mit der App von Ollee nutzen.';

  @override
  String get restoreFileBad => 'Das ist keine Rückkehrdatei, oder sie passt nicht zur Platine dieser Uhr.';

  @override
  String get restoreOlleeRow => 'Aus der Ollee-App holen';

  @override
  String get restoreOlleeBusy => 'Wird gelesen';

  @override
  String get restoreNeedOllee => 'Dafür brauchst du die Software von Ollee. BLE91 holt sie aus der Ollee-App auf diesem Telefon und behält eine Kopie.';

  @override
  String get restoreOlleeNoApp =>
      'Die Ollee-App ist nicht auf diesem Telefon. Installiere sie aus dem Play Store und versuche es erneut. Öffnen musst du sie nicht.';

  @override
  String restoreOlleeNoMatch(String chip) {
    return 'Die Ollee-App hat eine andere Version. Aktualisiere BLE91. Hilft das nicht, halte L und A 5 Sekunden gedrückt. Bei $chip installierst du mit der Ollee-App.';
  }

  @override
  String get restoreOlleeFail => 'Die Ollee-App ließ sich nicht lesen. Versuche es erneut.';

  @override
  String get rowWatchSoftware => 'Uhr-Software';

  @override
  String get rowInApp => 'Auf dem Telefon bereit';

  @override
  String get rowAppVersion => 'App-Version';

  @override
  String get rowNewVersion => 'Neue Version';

  @override
  String get rowVersions => 'Versionen';

  @override
  String get rowUpdateAvailable => 'Update verfügbar';

  @override
  String valueWatchUpdate(String version) {
    return 'Uhr $version';
  }

  @override
  String get updateAvailableTitle => 'Update verfügbar.';

  @override
  String get valueUpdateAvailable => 'Update verfügbar';

  @override
  String a11yBack(String target) {
    return 'Zurück: $target';
  }

  @override
  String valueDateTime(String date, String time) {
    return '$date, $time';
  }

  @override
  String get menuMain => 'Hauptmenü';

  @override
  String get menuSecond => 'Zweites Menü';

  @override
  String get a11yMenus => 'Menüs der Uhr';

  @override
  String get menu2EmptyBody => 'Das zweite Menü ist leer.';

  @override
  String get menu2Body => 'Halte an der Uhr die Taste unten links gedrückt, um es zu öffnen.';

  @override
  String get commonBack => 'Zurück';

  @override
  String get rowTheme => 'Design';

  @override
  String get themeLight => 'Hell';

  @override
  String get themeDark => 'Dunkel';

  @override
  String get rowLanguage => 'App-Sprache';

  @override
  String get langSystem => 'Telefonsprache';

  @override
  String get langSystemTitle => 'Wie das\nTelefon.';

  @override
  String get languageBody =>
      'Die Uhr nutzt diese Sprache ebenfalls, auch für die Tagesnamen. Bei anderen Sprachen als Türkisch, Englisch und Deutsch wird Englisch verwendet.';

  @override
  String get rowConnection => 'Verbindung';

  @override
  String get valueBackgroundOn => 'im Hintergrund';

  @override
  String get valueBackgroundOff => 'nur wenn geöffnet';

  @override
  String get connBgTitle => 'Immer\nan.';

  @override
  String get connFgTitle => 'Nur wenn\noffen.';

  @override
  String get connBgBody => 'Verbindet sich mit der Uhr und stellt die Uhrzeit, auch wenn die App geschlossen ist.';

  @override
  String get connFgBody => 'Die Uhr verbindet sich nur, wenn die App geöffnet ist.';

  @override
  String get menuModes => 'Modi';

  @override
  String a11yMenuFill(int used, int max) {
    return '$used von $max Plätzen belegt';
  }

  @override
  String get valueFixed => 'fest';

  @override
  String get menuPlusOne => '+1';

  @override
  String get a11yOutsideSlots => 'zählt nicht zu den Menüplätzen';

  @override
  String get valueNotInstalled => 'nicht installiert';

  @override
  String get modesBody => 'Alle Modi auf der Uhr und alle, die du hinzufügen kannst. Tippe einen an und wähle seinen Platz.';

  @override
  String get modNotInstalledTitle => 'Nicht auf\nder Uhr.';

  @override
  String get modInstallBody => 'Wähle ein Menü: Der Modus kommt auf die Uhr, ans Ende dieses Menüs.';

  @override
  String get modBothFull => 'Beide Menüs sind voll. Nimm zuerst einen Modus aus einem Menü.';

  @override
  String menuFullNamed(String menu, int used, int max) {
    return '$menu ist voll ($used/$max). Nimm zuerst einen Modus heraus.';
  }

  @override
  String menuFill(String menu, int used, int max) {
    return '$menu $used/$max';
  }

  @override
  String get menuAddHint => 'Um einen Modus hinzuzufügen, geh zu „Modi“.';

  @override
  String get addedToMain => 'Zum Hauptmenü hinzugefügt.';

  @override
  String get addedToSecond => 'Zum zweiten Menü hinzugefügt.';

  @override
  String get statusAdding => 'Wird hinzugefügt';

  @override
  String get addPlaceFailBody =>
      'Der Modus ist auf der Uhr, kam aber nicht ins Menü; er ist vorerst aus. Beim nächsten Versuch wird er nur noch dem Menü hinzugefügt.';

  @override
  String get mod00MoveBody => 'Die Uhr hat ihn aus einer alten Anordnung im zweiten Menü. Beim nächsten Schreiben wandert er ins Hauptmenü.';

  @override
  String get lostOffTitle => 'Aus.';

  @override
  String get lostOffBody => 'Solange er aus ist, zeigt die Uhr den Verloren-Modus nie.';

  @override
  String get lostNeedNumberBody => 'Bis du eine Nummer eingibst, startet der Verloren-Modus nicht, auch wenn er an ist.';

  @override
  String get lostAlwaysOnBody => 'Mit dieser Uhrsoftware ist der Verloren-Modus immer an; aktualisiere die Uhrsoftware, um ihn auszuschalten.';

  @override
  String get lostAfter36h => '36 Stunden';

  @override
  String get lostAfter5d => '5 Tage';

  @override
  String get valueLostReading => 'wird gelesen';

  @override
  String get valueLostUnknown => 'unbekannt';

  @override
  String get lostOnFailBody =>
      'Die Nummer ist auf der Uhr, aber der Verloren-Modus ließ sich nicht einschalten; er ist möglicherweise aus. Tippe auf der Seite des Verloren-Modus auf An.';

  @override
  String get totpOffFailBody =>
      'Die 2FA-Codes sind auf der Uhr aus oder gestoppt, daher wurde das Konto nicht hinzugefügt. Sind sie aus, wähle auf der Seite der 2FA-Codes unter Platz ein Menü; sind sie gestoppt, starte sie auf derselben Seite neu. Dann versuche es erneut.';

  @override
  String get menuMode => 'Modus';

  @override
  String a11yMoveUp(String label) {
    return 'Nach oben: $label';
  }

  @override
  String a11yMoveDown(String label) {
    return 'Nach unten: $label';
  }

  @override
  String a11yPosition(String label, int position) {
    return '$label, Position $position';
  }

  @override
  String get menuEditHint => 'Zum Umsortieren halte die Striche am Zeilenanfang gedrückt und zieh.';

  @override
  String get actionRemoveFromMenu => 'Aus dem Menü entfernen';

  @override
  String a11yRemoveFromMenu(String label) {
    return 'Aus dem Menü entfernen: $label';
  }

  @override
  String a11yDragHandle(String label) {
    return 'Zum Verschieben ziehen: $label';
  }

  @override
  String a11yRemovedFromMenu(String label) {
    return 'Aus dem Menü entfernt: $label';
  }

  @override
  String a11yRowValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get valueInMain => 'Hauptmenü';

  @override
  String get valueInSecond => 'zweites Menü';

  @override
  String get valueWhenLost => 'bei Verlust';

  @override
  String get modMainTitle => 'Haupt-\nmenü.';

  @override
  String get modSecondTitle => 'Zweites\nMenü.';

  @override
  String get modOffTitle => 'Aus.';

  @override
  String get modOffBody =>
      'Auf der Uhr geladen und seine Einstellungen gespeichert, aber in keinem Menü; er läuft nicht und belegt keinen Menüplatz. Fügst du ihn einem Menü hinzu, läuft er dort weiter, wo er aufgehört hat.';

  @override
  String get modOffAlarmBody =>
      'Seine Einstellungen sind auf der Uhr gespeichert, aber er ist in keinem Menü; Wecker und Stundensignal klingeln nicht, ihre Symbole auf der Uhr gehen aus. Die Weckzeiten bleiben gespeichert; fügst du ihn einem Menü hinzu, klingeln sie wieder. Er belegt keinen Menüplatz.';

  @override
  String get modOffAlarmOldBody =>
      'Seine Einstellungen sind auf der Uhr gespeichert und er ist in keinem Menü, aber Wecker und Stundensignal klingeln weiter. Er belegt keinen Menüplatz.';

  @override
  String get modOffCountdownBody =>
      'Seine Einstellungen sind auf der Uhr gespeichert, aber er ist in keinem Menü; Stoppuhr und Countdown sind angehalten, nicht zurückgesetzt. Sobald ST wieder in einem Menü ist, laufen sie dort weiter, wo sie aufgehört haben. Solange er aus ist, kann auch die App sie nicht starten. Er belegt keinen Menüplatz.';

  @override
  String get modOffCountdownOldBody =>
      'Seine Einstellungen sind auf der Uhr gespeichert und er ist in keinem Menü, aber Stoppuhr und Countdown laufen weiter. Er belegt keinen Menüplatz.';

  @override
  String get modOffFindBody => 'Solange er aus ist, funktioniert die Warnung bei Trennung nicht.';

  @override
  String get runStOffInline => 'Der Countdown ist aus: Stoppuhr und Countdown starten nicht. Füge ihn zuerst einem Menü hinzu.';

  @override
  String get valueStopped => 'gestoppt';

  @override
  String get modStoppedTitle => 'Gestoppt.';

  @override
  String get modStoppedBody =>
      'Der Modus ist auf der Uhr abgestürzt oder beschädigt; die Uhr hat ihn gestoppt, er läuft nicht. Du kannst ihn neu starten oder von der Uhr entfernen.';

  @override
  String get modStoppedMenuBody => 'Er behält seinen Platz im Menü und zählt weiter als Platz; dort erscheint er blass.';

  @override
  String get actionRestart => 'Neu starten';

  @override
  String get modFaultUid => 'Dieser Modus ist auf der Uhr schon installiert; die Liste wurde aktualisiert, du kannst es noch einmal versuchen.';

  @override
  String get modFaultStore =>
      'Der Speicher der Uhr konnte diesen Modus nicht aufnehmen (kein Platz mehr oder nicht lesbar); entferne einen anderen Modus von der Uhr und versuch es noch einmal.';

  @override
  String get modFaultNoSlot => 'Auf der Uhr ist kein Platz mehr für einen weiteren Modus; entferne einen Modus von der Uhr und versuch es noch einmal.';

  @override
  String get modFaultUnverified =>
      'Es ließ sich nicht prüfen, ob der Modus auf der Uhr dieser ist; zur Sicherheit wurde kein Schlüssel gesendet und nichts entfernt.';

  @override
  String get modLostTitle => 'Bei\nVerlust.';

  @override
  String get modClockBody => 'Die Uhrzeit-Anzeige ist der erste Bildschirm des Hauptmenüs; ihr Platz ist fest.';

  @override
  String get modKeepBody => 'Fest im Hauptmenü: lässt sich nicht ausschalten oder ins zweite Menü verschieben; hier koppelt sich das Telefon mit der Uhr.';

  @override
  String modLostBody(String after) {
    return 'Steht in keinem Menü; wenn an, erscheint er von selbst, wenn die Uhr $after lang weder Telefon noch Computer erreicht.';
  }

  @override
  String get rowPlace => 'Platz';

  @override
  String get rowModeSettings => 'Modus-Einstellungen';

  @override
  String get actionRemoveFromWatch => 'Von der Uhr entfernen';

  @override
  String get removeModeTitle => 'Modus\nlöschen?';

  @override
  String get removeModeBody => 'Der Modus wird von der Uhr gelöscht. Unter „Modi“ kannst du ihn wieder laden.';

  @override
  String get actionPickFile => 'Aus Datei installieren';

  @override
  String get updateRejectedBody => 'Die Uhr hat diese Software abgelehnt. Auf der Uhr hat sich nichts geändert.';

  @override
  String get updateFileBadBody => 'Diese Dateien sind keine BLE91-Software oder passen nicht zu dieser Uhr.';

  @override
  String get modeFind => 'Telefon - Laptop';

  @override
  String get mode2fa => '2FA-Codes';

  @override
  String get modeHttp => 'Anfragen vom Telefon';

  @override
  String get modeHa => 'Home Assistant';

  @override
  String get modeBall => 'Entscheidungskugel';

  @override
  String get findTitle => 'Telefon\nfinden.';

  @override
  String findBody(String chip) {
    return 'Drück an der Uhr in der Anzeige $chip die Taste A: Das Telefon klingelt sofort mit seinem Anrufklingelton, auch im Lautlosmodus. Drück erneut, um es zu stoppen.';
  }

  @override
  String get rowLeftBehind => 'Warnung bei Trennung';

  @override
  String get rowLeftBehindAfter => 'Warnung nach (min)';

  @override
  String findLeftBody(int minutes) {
    return 'Ist die Verbindung $minutes Minuten lang getrennt, piept die Uhr zweimal.';
  }

  @override
  String get ringTitle => 'Klingelt.';

  @override
  String get ringBody => 'Die Uhr sucht das Telefon. Stopp es, sobald du es gefunden hast.';

  @override
  String get actionStopRing => 'Stoppen';

  @override
  String get totpNoneTitle => 'Keine\nKonten.';

  @override
  String totpCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count Konten.', one: '$count Konto.');
    return '$_temp0';
  }

  @override
  String get totpBody => 'Die Uhr berechnet den Code selbst, ohne Telefon. Der Schlüssel wird auf die Uhr geschrieben und bleibt nicht auf dem Telefon.';

  @override
  String totpKeysBody(String chip) {
    return 'In der Anzeige $chip zeigt die Uhr den Namen des Kontos. A wechselt zum nächsten Konto, L zeigt den Code, noch einmal L führt zurück zu den Namen; solange der Code zu sehen ist, macht A nichts. Der Code schließt sich, wenn du die Anzeige verlässt; M wechselt immer zum nächsten Modus.';
  }

  @override
  String get actionAddAccount => 'Konto hinzufügen';

  @override
  String get totpKeyTitle => 'Schlüssel?';

  @override
  String get totpKeyHint => 'Füge den Schlüssel ein, den die Website in ihren 2FA-Einstellungen anzeigt.';

  @override
  String get a11yTotpKey => '2FA-Schlüssel';

  @override
  String get totpLabelTitle => 'Name auf\nder Uhr?';

  @override
  String get totpLabelHint => 'Steht auf der Uhr als Name des Kontos: bis zu 6 Buchstaben, Ziffern oder Bindestriche.';

  @override
  String get a11yTotpLabel => 'Name auf der Uhr';

  @override
  String a11yTotpPreview(String name) {
    return 'Auf der Uhr: $name';
  }

  @override
  String totpNameOdd(String letters) {
    return 'Kann auf der Uhr anders aussehen: $letters. An der 1. und 3. Stelle leuchten oberer und unterer Strich zusammen.';
  }

  @override
  String get totpAccountBody => 'Der Code wechselt alle 30 Sekunden. Er bleibt richtig, weil die Uhr ihre Zeit vom Telefon bekommt.';

  @override
  String get rowWatchName => 'Name auf der Uhr';

  @override
  String get rowAdded => 'Hinzugefügt';

  @override
  String get actionDeleteFromWatch => 'Von der Uhr löschen';

  @override
  String get actionRenameOnWatch => 'Namen auf der Uhr ändern';

  @override
  String get totpRenameTitle => 'Neuer Name?';

  @override
  String get totpRenameHint => 'Nur der Name auf der Uhr ändert sich; der Schlüssel bleibt auf der Uhr. Bis zu 6 Buchstaben, Ziffern oder Bindestriche.';

  @override
  String get totpDeleteTitle => 'Konto\nlöschen?';

  @override
  String get totpDeleteBody =>
      'Der Schlüssel wird von der Uhr gelöscht; das Telefon hat keine Kopie. Um das Konto wieder hinzuzufügen, brauchst du einen neuen Schlüssel von der Website.';

  @override
  String get httpNoneTitle => 'Leer.';

  @override
  String httpCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count Anfragen.', one: '$count Anfrage.');
    return '$_temp0';
  }

  @override
  String httpBody(String chip) {
    return 'In der Anzeige $chip geht ein Tastendruck an das Telefon; das Telefon sendet die Anfrage und schreibt das Ergebnis auf die Uhr. Das Telefon muss verbunden sein.';
  }

  @override
  String get keyA => 'A';

  @override
  String get keyALong => 'A lang';

  @override
  String get keyL => 'L';

  @override
  String get keyLLong => 'L lang';

  @override
  String get valueEmpty => 'leer';

  @override
  String get httpEditTitle => 'Anfrage?';

  @override
  String get httpEditHint => 'Gib die Adresse ein. Die Uhr zeigt die ersten 6 Zeichen des Ergebnisses.';

  @override
  String get a11yHttpUrl => 'Adresse der Anfrage';

  @override
  String get rowMethod => 'Methode';

  @override
  String get rowOnWatch => 'Auf der Uhr';

  @override
  String get httpShowCode => 'Code';

  @override
  String get httpShowReply => 'Antwort';

  @override
  String get actionSave => 'Speichern';

  @override
  String get actionClearButton => 'Taste leeren';

  @override
  String get haReadyTitle => 'Bereit.';

  @override
  String get haNoKeyTitle => 'Kein\nSchlüssel.';

  @override
  String get haBody =>
      'Die Uhr sendet ohne Telefon an Home Assistant: einfacher, doppelter und langer Druck auf A und L. Füge sie in Home Assistant als BTHome-Gerät hinzu.';

  @override
  String get rowDevice => 'Gerät';

  @override
  String get rowKey => 'Schlüssel';

  @override
  String get actionMakeKey => 'Schlüssel erzeugen';

  @override
  String get haKeyTitle => 'Schlüssel.';

  @override
  String get haKeyBody => 'Home Assistant fragt nach diesem Schlüssel, wenn du das Gerät hinzufügst. Gib ihn an niemanden weiter.';

  @override
  String get actionCopy => 'Kopieren';

  @override
  String get a11yCopied => 'Kopiert.';

  @override
  String get actionNewKey => 'Neuen Schlüssel erzeugen';

  @override
  String get haNewTitle => 'Neuer\nSchlüssel?';

  @override
  String get haNewBody => 'Der alte Schlüssel funktioniert dann nicht mehr; du musst den neuen in Home Assistant eingeben.';

  @override
  String get ballTitle => 'Frag.';

  @override
  String ballBody(String chip) {
    return 'Stell deine Frage in Gedanken und drück dann in der Anzeige $chip die Taste A. Die Uhr zeigt eine von fünf Antworten.';
  }

  @override
  String get ballYes => 'ja';

  @override
  String get ballNo => 'nein';

  @override
  String get ballHalf => 'fifty-fifty';

  @override
  String get ballSure => 'sicher';

  @override
  String get ballSoon => 'bald';

  @override
  String get rowScreenTexts => 'Displaytexte';

  @override
  String get textsTitle => 'Display-\ntexte';

  @override
  String valueTexts(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count Texte', one: '$count Text');
    return '$_temp0';
  }

  @override
  String valueTextsChanged(int count) {
    return '$count geändert';
  }

  @override
  String get textChanged => 'geändert';

  @override
  String get groupDaysTr => 'Türkische Tagesnamen';

  @override
  String get groupDaysEn => 'Englische Tagesnamen';

  @override
  String get groupDaysDe => 'Deutsche Tagesnamen';

  @override
  String get groupTopLeft => 'Oben links';

  @override
  String get groupMainLine => 'Hauptzeile';

  @override
  String get groupBluetooth => 'Bluetooth';

  @override
  String get txtModeName => 'Modusname';

  @override
  String get txtStopwatch => 'Stoppuhr';

  @override
  String get txtSleepOff => 'Displayruhe aus';

  @override
  String get txtSleepNight => 'Displayruhe nachts';

  @override
  String get txtSleepAlways => 'Displayruhe immer';

  @override
  String get txtDaysMark => 'Zeichen für Resttage';

  @override
  String get txtDaysUnknown => 'Resttage unbekannt';

  @override
  String get txtSeconds => 'Sekunden';

  @override
  String get txtMark => 'Zeichen';

  @override
  String get txtPairOpen => 'Kopplung offen';

  @override
  String get txtBtOn => 'Eingeschaltet';

  @override
  String get txtBtOff => 'Ausgeschaltet';

  @override
  String get txtPairFail => 'Kopplung fehlgeschlagen';

  @override
  String get txtLost => 'Verloren';

  @override
  String get txtMessage => 'Nachricht';

  @override
  String get txtPhoneLinked => 'Telefon verbunden';

  @override
  String get txtNoPhone => 'Kein Telefon';

  @override
  String get txtRinging => 'Klingelt';

  @override
  String get txtBluetoothOff => 'Bluetooth aus';

  @override
  String get txtAlertOn => 'Warnung an';

  @override
  String get txtAlertOff => 'Warnung aus';

  @override
  String get txtNoAccounts => 'Keine Konten';

  @override
  String get txtTimeNotSet => 'Uhrzeit nicht gestellt';

  @override
  String get txtWaiting => 'Wartet';

  @override
  String get txtSent => 'Gesendet';

  @override
  String get txtNoReply => 'Keine Antwort';

  @override
  String get txtNoKey => 'Kein Schlüssel';

  @override
  String get txtReady => 'Bereit';

  @override
  String get txtNotSent => 'Nicht gesendet';

  @override
  String get txtYes => 'Ja';

  @override
  String get txtNo => 'Nein';

  @override
  String get txtHalf => 'Fifty-fifty';

  @override
  String get txtSure => 'Sicher';

  @override
  String get txtSoon => 'Bald';

  @override
  String get placeTopLeft => 'Die zwei Stellen oben links';

  @override
  String get placeMainLine => 'Alle sechs Stellen der Hauptzeile';

  @override
  String placeMainOne(int digit) {
    return 'Hauptzeile, Stelle $digit';
  }

  @override
  String placeMainTwo(int first, int second) {
    return 'Hauptzeile, Stellen $first und $second';
  }

  @override
  String get editTextHint => 'Tippe auf einen Strich, um ihn ein- oder auszuschalten.';

  @override
  String get tieMiddle => 'Der mittlere Strich sieht wie zwei Teile aus, ist aber eine Leitung.';

  @override
  String get tieSecond => 'An der zweiten Stelle sind die zwei rechten Striche eine Leitung, die zwei linken auch: Sie leuchten paarweise.';

  @override
  String tieTopBottomOne(int digit) {
    return 'An Stelle $digit sind oberer und unterer Strich eine Leitung: Sie leuchten zusammen.';
  }

  @override
  String tieTopBottomTwo(int first, int second) {
    return 'An den Stellen $first und $second sind oberer und unterer Strich eine Leitung: Sie leuchten zusammen.';
  }

  @override
  String get rowStartFromLetters => 'Mit Buchstaben beginnen';

  @override
  String get actionReset => 'Zurücksetzen';

  @override
  String get actionShowOnWatch => 'Auf der Uhr zeigen';

  @override
  String get statusShowingOnWatch => 'Wird auf der Uhr gezeigt';

  @override
  String get readCustom => 'eigen';

  @override
  String get readBlank => 'leer';

  @override
  String get a11yPrevText => 'Vorheriger Text';

  @override
  String get a11yNextText => 'Nächster Text';

  @override
  String a11yTextPlace(String place) {
    return 'Platz auf der Uhr: $place';
  }

  @override
  String a11yDigit(int digit) {
    return 'Stelle $digit';
  }

  @override
  String a11yWire(int digit, String wire) {
    return 'Stelle $digit, $wire';
  }

  @override
  String get segTop => 'oben';

  @override
  String get segUpperRight => 'oben rechts';

  @override
  String get segLowerRight => 'unten rechts';

  @override
  String get segBottom => 'unten';

  @override
  String get segLowerLeft => 'unten links';

  @override
  String get segUpperLeft => 'oben links';

  @override
  String get segMiddle => 'Mitte';

  @override
  String get segMiddleVertical => 'Mitte senkrecht';

  @override
  String get segDot => 'Punkt';

  @override
  String get segRightPair => 'beide rechten senkrechten';

  @override
  String get segLeftPair => 'beide linken senkrechten';

  @override
  String get segTopBottom => 'oben und unten';

  @override
  String get segTopBottomMiddle => 'oben, unten und Mitte';

  @override
  String get textsNoneFree => 'Kein Platz mehr auf der Uhr: Höchstens 32 Texte lassen sich ändern.';

  @override
  String get rowMacLock => 'Mac-Sperre';

  @override
  String get macLockTitle => 'Mac\nsperren.';

  @override
  String get macLockBody =>
      'Funktioniert, solange die Uhr mit diesem Mac verbunden ist, auch bei geschlossenem Fenster. Er wird nur gesperrt; zum Entsperren brauchst du dein Passwort.';

  @override
  String get macLockAwayBody => 'Sperrt sofort, wenn die Verbindung zur Uhr abbricht, auch während du den Mac benutzt. Die Signalstärke spielt keine Rolle.';

  @override
  String get rowMacLockFind => 'Von der Uhr sperren';

  @override
  String get rowMacLockAway => 'Sperren bei Trennung';

  @override
  String get actionLockNow => 'Jetzt sperren';

  @override
  String findBodyMac(String chip) {
    return 'Drück an der Uhr in der Anzeige $chip die Taste A: Der Mac wird sofort gesperrt.';
  }

  @override
  String findBodyMacOff(String chip) {
    return 'Von der Uhr sperren ist aus: Drückst du in der Anzeige $chip die Taste A, passiert am Mac nichts. Zum Einschalten: Einstellungen > Mac-Sperre.';
  }

  @override
  String get alarmDaily => 'täglich';

  @override
  String get alarmWeekdays => 'werktags';

  @override
  String get alarmWeekend => 'am Wochenende';

  @override
  String get alarmOnce => 'einmal';

  @override
  String alarmsBody(String chip) {
    return 'Der Wecker mit $chip lässt sich auch mit den Tasten der Uhr stellen.';
  }

  @override
  String alarmNext(String day) {
    return 'Nächster Wecker: $day.';
  }

  @override
  String get alarmEditBody => 'Ohne ausgewählten Tag klingelt er einmal.';

  @override
  String get alarmSnoozeBody => 'Beim Klingeln verschiebt die Taste oben links um 5 Minuten, die anderen Tasten schalten ihn aus.';

  @override
  String get rowDays => 'Tage';

  @override
  String get rowTune => 'Rhythmus';

  @override
  String get tuneClassic => 'Klassisch';

  @override
  String get tuneSlow => 'Langsam';

  @override
  String get tuneFast => 'Schnell';

  @override
  String get tuneRising => 'Steigend';

  @override
  String get rowSnooze => 'Schlummern';

  @override
  String get actionPlayOnWatch => 'Auf der Uhr abspielen';

  @override
  String get actionAddAlarm => 'Wecker hinzufügen';

  @override
  String get actionDeleteAlarm => 'Wecker löschen';

  @override
  String a11yAlarmOnOff(String time) {
    return 'Wecker $time';
  }

  @override
  String get optAuto => 'Automatisch';

  @override
  String get optManual => 'Von Hand';

  @override
  String get actionSetTime => 'Uhrzeit von Hand stellen';

  @override
  String get timeManualTitle => 'Von Hand.';

  @override
  String get timeManualBody => 'Beim Verbinden bleibt die Uhrzeit unverändert. Weicht sie von der echten Zeit ab, sind 2FA-Codes ungültig.';

  @override
  String timeSetBody(String date) {
    return '$date. Beim Schreiben wird das automatische Stellen ausgeschaltet.';
  }

  @override
  String get unitDay => 'Tag';

  @override
  String get unitMonth => 'Monat';

  @override
  String get unitYear => 'Jahr';

  @override
  String get rowStopwatch => 'Stoppuhr';

  @override
  String get rowPresets => 'Vorgaben (min)';

  @override
  String get runStart => 'Start';

  @override
  String get runPause => 'Pause';

  @override
  String get runStop => 'Stopp';

  @override
  String get runReset => 'Zurücksetzen';

  @override
  String menuOffBody(String when) {
    return 'Uhr nicht verbunden (zuletzt $when); zum Sortieren oder Entfernen in die Nähe bringen.';
  }

  @override
  String modesOffBody(String when) {
    return 'Uhr nicht verbunden (zuletzt $when); zum Laden oder Verschieben eines Modus in die Nähe bringen.';
  }

  @override
  String get ownerAdd => 'Besitzer hinzufügen';

  @override
  String get ownerEmptyTitle => 'Besitzer?';

  @override
  String get ownerFoundTitle => 'Hat einen\nBesitzer.';

  @override
  String get ownerFieldName => 'Name';

  @override
  String get ownerFieldMail => 'E-Mail';

  @override
  String get ownerFieldPhone => 'Telefon';

  @override
  String get ownerBody =>
      'Damit dich erreichen kann, wer deine Uhr findet, falls du sie verlierst. Was du schreibst, wird auf der Uhr gespeichert; alle, die sich mit der BLE91-App mit ihr verbinden, sehen es. Schreib nur, was du zeigen willst.';

  @override
  String get ownerClearBody => 'Zum Löschen das Feld leeren und auf die Uhr schreiben.';

  @override
  String get ownerFoundBody => 'Wenn du sie gefunden hast, gib Bescheid.';

  @override
  String get ownerMineAction => 'Das ist meine Uhr';

  @override
  String get ownerBadChar => 'Die Uhr nimmt ein Zeichen in diesem Feld nicht an (| oder ein unsichtbares Steuer- oder Richtungszeichen); lösch es.';

  @override
  String get ownerFaultInvalid => 'Die Uhr hat ein Feld nicht angenommen: ein ungültiges Zeichen oder zu lang. Nicht geschriebene Felder sind unverändert.';

  @override
  String get ownerFaultStore => 'Kein Platz auf der Uhr; die Karte konnte nicht geschrieben werden. Nicht geschriebene Felder sind unverändert.';

  @override
  String a11yOwnerCard(String lines) {
    return 'Besitzer, $lines. Bearbeiten';
  }

  @override
  String a11yOwnerCardOff(String lines) {
    return 'Besitzer, $lines';
  }

  @override
  String get a11yOwnerFound => 'Besitzer dieser Uhr';

  @override
  String get importRow => 'Modus aus Datei hinzufügen';

  @override
  String foreignModeFallback(int slot) {
    return 'Modus $slot';
  }

  @override
  String get modStarLegend => '* Modus eines anderen Autors.';

  @override
  String a11yForeignMode(String name) {
    return 'Aus einer Datei hinzugefügter Modus: $name';
  }

  @override
  String get valueNoAuthor => '--';

  @override
  String get authorKnown => 'Du hast schon einen Modus dieses Autors installiert.';

  @override
  String get authorNew => 'Neuer Autor. Vergleiche den Fingerabdruck mit dem, den der Autor veröffentlicht hat.';

  @override
  String get authorChanged => 'Achtung: Der Autor dieses Modus hat sich geändert.';

  @override
  String authorNameChanged(String oldName, String newName) {
    return 'Der Name dieses Autors hat sich geändert: $newName statt $oldName.';
  }

  @override
  String authorNameTaken(String name) {
    return 'Achtung: Unter dem Namen $name hast du schon einen anderen Fingerabdruck installiert.';
  }

  @override
  String get importReservedName => 'Diese Datei verwendet den Namen BLE91; sie wird nicht installiert.';

  @override
  String get importUpdateNote => 'Neue Version des Modus auf der Uhr; seine Einstellungen bleiben.';

  @override
  String get importWatchFpLabel => 'Fingerabdruck auf der Uhr';

  @override
  String get importFullFpLabel => 'Vollständiger Fingerabdruck';

  @override
  String get rowSize => 'Größe';

  @override
  String valueKilobytes(String value) {
    return '$value KB';
  }

  @override
  String get importRejectTitle => 'Nicht\nmöglich.';

  @override
  String get importBadFile => 'Das ist keine Modusdatei.';

  @override
  String get importBadDamaged => 'Die Datei ist beschädigt oder wurde verändert.';

  @override
  String get importBadSize => 'Die Datei ist beschädigt oder zu groß für die Uhr.';

  @override
  String get importBadApi => 'Dieser Modus passt nicht zur Softwareversion der Uhr.';

  @override
  String get importBadKey => 'Die Autorangaben in der Datei sind ungültig.';

  @override
  String get importBadUid => 'Diese Datei nutzt die Kennnummer eines der eigenen Modi von BLE91; aus Sicherheitsgründen wird sie nicht installiert.';

  @override
  String get importSameIdOther => 'Ein anderer Modus auf der Uhr nutzt dieselbe Nummer. Entferne ihn zuerst.';

  @override
  String get importListBroken => 'Die Modusliste der Uhr wirkt beschädigt; zur Sicherheit wird nichts installiert. Verbinde neu und versuch es noch einmal.';

  @override
  String get importSameVersion => 'Diese Version ist schon auf der Uhr.';

  @override
  String get importOldFw => 'Aktualisiere zuerst die Software der Uhr.';

  @override
  String get importRefused => 'Die Uhr hat diesen Modus nicht angenommen. Auf der Uhr hat sich nichts geändert.';

  @override
  String get actionPickOtherFile => 'Andere Datei wählen';

  @override
  String get importWaitTitle => 'An der Uhr\nbestätigen.';

  @override
  String get importWaitBody => 'Vergleiche den Fingerabdruck auf der Uhr. Stimmt er, drück A; sonst drück L.';

  @override
  String valueSecondsLeft(int seconds) {
    return '$seconds s';
  }

  @override
  String a11yTimeLeft(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(seconds, locale: localeName, other: '$seconds Sekunden', one: '$seconds Sekunde');
    return 'Noch $_temp0';
  }

  @override
  String get importNotInstalledTitle => 'Nicht\ninstalliert.';

  @override
  String get importCancelled => 'Du hast auf der Uhr L gedrückt oder die Zeit ist abgelaufen. Auf der Uhr hat sich nichts geändert.';

  @override
  String get importBusyTitle => 'Uhr\nbelegt.';

  @override
  String get importBusy => 'Du hast an der Uhr L gedrückt, deshalb nimmt sie 1 Minute lang keinen neuen Modus an. Versuch es in einer Minute noch einmal.';

  @override
  String importBusySeconds(int seconds) {
    return 'Du hast an der Uhr L gedrückt, deshalb nimmt sie 1 Minute lang keinen neuen Modus an. Versuch es in etwa $seconds s noch einmal.';
  }

  @override
  String get importBusyWaiting =>
      'Auf der Uhr wartet ein anderer Modus auf Bestätigung oder wird gerade installiert. Versuch es noch einmal, wenn er fertig ist.';

  @override
  String get importLostTitle => 'Getrennt.';

  @override
  String get importLostBody => 'Drückst du A auf der Uhr, wird der Modus trotzdem installiert. Sonst nicht. Das Ergebnis siehst du unter Modi.';

  @override
  String get importLostEarlyBody => 'Der Modus wurde nicht installiert. Nach dem Verbinden erneut versuchen.';

  @override
  String get importUpdated => 'Neue Version installiert.';

  @override
  String get importUnplaced => 'Der Modus ist installiert, kam aber nicht ins Menü; er ist vorerst aus. Wähle unter Platz ein Menü.';

  @override
  String get foreignBody => 'In der App hat er keine Einstellungen.';

  @override
  String get rowFingerprint => 'Fingerabdruck';

  @override
  String get foreignNoInfo19 => 'Name und Fingerabdruck erscheinen, sobald die Software der Uhr aktualisiert ist.';

  @override
  String get removeForeignBody => 'Der Modus wird von der Uhr gelöscht. Um ihn wieder zu installieren, brauchst du seine Datei.';

  @override
  String get importOlder => 'Auf der Uhr ist schon eine neuere Version dieses Modus.';

  @override
  String get modSummaryClock => 'Zeigt Wochentag, Datum und Uhrzeit mit Sekunden. Bei Verbindung mit dem Telefon stellt sich die Uhrzeit von selbst.';

  @override
  String get modSummaryAlarm =>
      'Bis zu sechs Wecker über die App, jeder mit eigenen Tagen, Rhythmus und Schlummern. Auch das Stundensignal schaltest du hier ein.';

  @override
  String get modSummaryCountdown =>
      'Die Stoppuhr misst Zeiten und Runden. Der Countdown piept und leuchtet, wenn die Zeit um ist. Beide laufen im Hintergrund weiter.';

  @override
  String get modSummarySleep =>
      'Zeigt die restlichen Batterietage und die Spannung. Hier stellst du den Displayschlaf ein, um Batterie zu sparen. L lang öffnet die Kopplung für ein neues Telefon oder einen Computer (bL OPEn).';

  @override
  String get modSummaryLost => 'Erreicht die Uhr 36 Stunden lang weder Telefon noch Computer, zeigt sie deine Nummer, damit der Finder dich anrufen kann.';

  @override
  String get modSummaryFind => 'Mit A klingelt dein Telefon, am Mac wird er gesperrt. Lässt du das Telefon liegen, piept die Uhr; L lang schaltet das ein.';

  @override
  String get modSummary2fa => 'Die Uhr erzeugt und zeigt 2FA-Codes selbst, für bis zu 6 Konten. Der geheime Schlüssel bleibt auf der Uhr; kein Telefon nötig.';

  @override
  String get modSummaryHttp =>
      'Ein Tastendruck lässt das verbundene Telefon oder den Mac eine Webadresse aufrufen, etwa um Licht einzuschalten. Die Antwort zeigt die Uhr.';

  @override
  String get modSummaryHa =>
      'Die Uhrtasten steuern Lichter und Geräte per Bluetooth; Home Assistant oder ein Empfänger erhält das verschlüsselte Signal. Ohne Telefon.';

  @override
  String get modSummaryBall => 'Denk an eine Frage und drück A: Die Uhr zeigt zufällig eine von fünf Antworten. Ein Spiel für unentschlossene Momente.';

  @override
  String get modNoAbout => 'Der Autor hat für diesen Modus keine Beschreibung hinzugefügt.';

  @override
  String get rowAuthorName => 'Name des Autors';

  @override
  String get rowGithubName => 'GitHub-Name';

  @override
  String get rowModVersion => 'Version';

  @override
  String get authorNameNote => 'Den Namen schreibt der Autor selbst; er wird nicht geprüft. Verlassen kannst du dich auf den Fingerabdruck.';

  @override
  String get authorGithubNote => 'Vergleiche den vollständigen Fingerabdruck mit dem auf der GitHub-Seite des Autors.';

  @override
  String authorNameChangedTaken(String oldName, String newName) {
    return 'Achtung: Dieser Autor hat seinen Namen von $oldName in $newName geändert. Unter diesem Namen hast du schon einen anderen Fingerabdruck installiert.';
  }

  @override
  String get importManifestIgnored => 'Die Modusangaben in der Datei waren nicht lesbar und werden ignoriert. Der Modus lässt sich trotzdem installieren.';

  @override
  String get rowSource => 'Herkunft';

  @override
  String get valueSourceFile => 'Datei';

  @override
  String get valueSourceBundled => 'BLE91-Update';

  @override
  String get rowNewerVersion => 'Neue Version verfügbar';

  @override
  String get modKeysTitle => 'Was er auf der Uhr macht';

  @override
  String a11yBundledMode(String name) {
    return 'Mit der App gelieferter Modus: $name';
  }

  @override
  String get foreignSettingsRow => 'Einstellungen';

  @override
  String get foreignSettingsTitle => 'Einstellungen.';

  @override
  String get foreignSettingsNote => 'Diese Einstellungen liegen unverschlüsselt auf der Uhr und gehen nur an diesen Mod.';

  @override
  String get foreignSettingsBusy => 'Die Uhr schreibt gerade nicht; gleich wird es erneut versucht.';

  @override
  String get foreignSettingsFull => 'Der Platz dieses Mods auf der Uhr ist voll; die Einstellungen wurden nicht geschrieben.';

  @override
  String get foreignSettingsOld => 'Aktualisiere zuerst die Uhrsoftware, um Einstellungen zu nutzen.';

  @override
  String get modAboutRow => 'Über diesen Mod';

  @override
  String get importSendTitle => 'Wird zur\nUhr gesendet';

  @override
  String get importSendBody => 'Noch nicht installiert; er wird installiert, sobald du an der Uhr bestätigst.';

  @override
  String get importSendBodyApproved => 'Du hast auf der Uhr bestätigt. Der Modus wird installiert, sobald das Senden fertig ist.';

  @override
  String get importLostSentBody => 'Das Senden war fertig, der Modus ist vielleicht installiert. Das Ergebnis siehst du unter Modi.';

  @override
  String get rowWatchLight => 'Uhrlicht';

  @override
  String get lightTitle => 'Licht.';

  @override
  String get lightBody =>
      'Wenn du L drückst, leuchtet das Licht der Uhr so lange und in dieser Farbe. Soll es an bleiben, halte M und drücke L; genauso schaltest du es wieder aus.';

  @override
  String get rowLightDuration => 'Dauer';

  @override
  String get rowLightColor => 'Farbe';

  @override
  String valueLight(int seconds, String color) {
    return '$seconds s, $color';
  }

  @override
  String get lightOld => 'Aktualisiere zuerst die Uhrsoftware, um das Licht einzustellen.';

  @override
  String get colorGreen => 'Grün';

  @override
  String get colorBlue => 'Blau';

  @override
  String get colorRed => 'Rot';

  @override
  String get colorYellow => 'Gelb';

  @override
  String get colorCyan => 'Türkis';

  @override
  String get colorPurple => 'Lila';

  @override
  String get colorWhite => 'Weiß';

  @override
  String valueAppUpdate(String version) {
    return 'App $version';
  }

  @override
  String get actionUpdateApp => 'App aktualisieren';

  @override
  String get statusChecking => 'Wird geprüft';

  @override
  String get appCheckFail => 'Versionsinfo nicht erhalten. Prüfe deine Internetverbindung.';

  @override
  String appUpdateBody(String size) {
    return 'Die neue App wird von GitHub geladen ($size MB) und vor der Installation geprüft. Neue Uhrsoftware ist darin enthalten, falls es welche gibt.';
  }

  @override
  String get appUpdateMacBody => 'Lade die neue Version von der Download-Seite, beende die App und ersetze die alte. Deine Einstellungen bleiben erhalten.';

  @override
  String get appUpdateIosBody => 'Die iPhone-Version wird vom Computer installiert. Aktualisiere dort den Quellcode und installiere die App erneut.';

  @override
  String get actionDownload => 'Herunterladen';

  @override
  String get actionOpenDownloads => 'Download-Seite öffnen';

  @override
  String get appDownTitle => 'Lädt';

  @override
  String get appDownBody => 'Lass die App geöffnet, bis der Download fertig ist.';

  @override
  String get appInstTitle => 'Geladen.';

  @override
  String get appInstBody =>
      'Android bittet um Bestätigung. Beim ersten Mal erlaubst du BLE91 auch, Apps zu installieren. Bei der Installation schließt sich die App. Öffnet sie sich nicht von selbst, öffne sie wieder. Deine Einstellungen bleiben erhalten.';

  @override
  String get actionInstallApp => 'App installieren';

  @override
  String get appFailNet => 'Der Download wurde nicht fertig. Prüfe deine Internetverbindung und versuche es erneut.';

  @override
  String get appFailFile => 'Die geladene Datei konnte nicht geprüft werden und wurde gelöscht. Es wurde nichts installiert.';

  @override
  String get appFailSpace => 'Auf dem Telefon ist nicht genug Platz. Schaffe Platz und versuche es erneut.';

  @override
  String get appFailInstall => 'Android hat diese Datei nicht installiert. Deine App ist unverändert.';

  @override
  String get actionOpenStore => 'Play Store öffnen';

  @override
  String get pairNoCopyTitle => 'Kein Rückweg\nbereit.';

  @override
  String get pairNoCopyBody =>
      'Die Uhr ist noch nicht gelöscht. Um später zu Ollee zurückzukehren, installiere zuerst die Ollee-App auf diesem Telefon. BLE91 holt sich daraus eine Kopie; öffnen musst du sie nicht.';

  @override
  String get pairNoCopyFail => 'Die Uhr ist noch nicht gelöscht. Die Ollee-App ließ sich nicht lesen, deshalb gibt es keine Kopie für den Rückweg.';

  @override
  String pairNoCopyOther(String chip) {
    return 'Die Uhr ist noch nicht gelöscht. Die Software in der Ollee-App ist eine andere Version als die, die BLE91 kennt; es gibt keine Kopie. Nach der Installation geht der Rückweg nur mit der Ollee-App, während die Uhr $chip zeigt.';
  }

  @override
  String get pairNoCopyGoOn => 'Ohne Kopie weiter';

  @override
  String get pairCopyReady => 'Die Kopie für den Rückweg zu Ollee ist bereit.';

  @override
  String get pairCopyNone => 'Es gibt keine Kopie für den Rückweg.';

  @override
  String get pairCopyOtherDevice => 'Von diesem Gerät aus kannst du nicht zu Ollee zurück. Dafür brauchst du ein Android-Telefon mit der Ollee-App.';
}

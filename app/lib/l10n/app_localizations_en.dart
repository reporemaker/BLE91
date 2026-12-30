// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get tabWatch => 'Watch';

  @override
  String get tabFaces => 'Faces';

  @override
  String get tabSettings => 'Settings';

  @override
  String get commonOn => 'On';

  @override
  String get commonOff => 'Off';

  @override
  String get valueOn => 'on';

  @override
  String get valueOff => 'off';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonContinue => 'Continue';

  @override
  String get actionSearchAgain => 'Search again';

  @override
  String get actionRetry => 'Try again';

  @override
  String get actionStartOver => 'Start over';

  @override
  String get actionWriteToWatch => 'Save to watch';

  @override
  String get actionInstallSoftware => 'Install software';

  @override
  String get actionOpenSettings => 'Open Settings';

  @override
  String get statusWriting => 'Saving';

  @override
  String valueToday(String time) {
    return 'today $time';
  }

  @override
  String valueYesterday(String time) {
    return 'yesterday $time';
  }

  @override
  String valueDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days days', one: '$days day');
    return '$_temp0';
  }

  @override
  String valueBattery(String percent, int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days days', one: '$days day');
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
  String get valueNone => 'none';

  @override
  String get valueWorking => 'working';

  @override
  String get searchTitle => 'Searching';

  @override
  String get lostTitle => 'No\nwatch.';

  @override
  String get a11yWatchConnected => 'Watch connected';

  @override
  String get a11yWatchNotConnected => 'Watch not connected';

  @override
  String a11yDecrease(String label) {
    return '$label: decrease';
  }

  @override
  String a11yIncrease(String label) {
    return '$label: increase';
  }

  @override
  String get a11ySaved => 'Saved to watch.';

  @override
  String get a11yTabs => 'Sections';

  @override
  String get pairIdleTitle => 'Pair your\nwatch';

  @override
  String get pairIdleBody => 'Keep the time right, see the battery, update the software. No account needed.';

  @override
  String get pairIdleAction => 'Find watch';

  @override
  String get pairDeniedTitle => 'Access\nis off.';

  @override
  String get pairDeniedBody => 'Finding the watch needs Bluetooth access.';

  @override
  String get btOffTitle => 'Bluetooth';

  @override
  String get pairBtOffBody => 'Bluetooth is off on your phone. Turn it on and the search starts on its own.';

  @override
  String get pairSearchBody => 'Bring the watch next to your phone.';

  @override
  String get pairFoundTitle => 'Found.';

  @override
  String get deviceNear => 'right here';

  @override
  String get deviceFar => 'farther away';

  @override
  String get pairPickTitle => 'Which one?';

  @override
  String get pairAllow1Title => 'Go to\n00.';

  @override
  String pairAllow1Body(String chip) {
    return 'Press the watch’s bottom-left button until the display shows $chip.';
  }

  @override
  String get pairAllow1Action => 'It shows 00';

  @override
  String get pairAllow2Title => 'Hold\ndown.';

  @override
  String pairAllow2Body(String chip) {
    return 'Hold the top-left button for 2 seconds. The display shows $chip.';
  }

  @override
  String get pairAllow2Action => 'It shows bL OPEn';

  @override
  String get pairAllow2NoWindow => 'It doesn’t show bL OPEn';

  @override
  String get pairCodeTitle => 'Type\nthe code.';

  @override
  String get pairCodeBody => 'A 6-digit code is on the watch. Type the same code here. The app never shows the code, it only checks it.';

  @override
  String get pairEnterCodeHint => '6-digit code from the watch';

  @override
  String get pairConfirmAction => 'Confirm';

  @override
  String get pairConnectTitle => 'Connecting';

  @override
  String get pairConnectBody => 'The watch is preparing the code. Keep it close.';

  @override
  String get pairWindowTitle => 'Pairing\nis closed.';

  @override
  String pairWindowHint(String chip) {
    return 'On the watch, hold L on the 00 face. When it shows $chip, the code follows.';
  }

  @override
  String get pairPressAOnWatch => 'Correct.\nPress A.';

  @override
  String pairPressABody(String chip) {
    return 'Press A, the button on the right of the watch. Once paired, the watch shows $chip for 2 seconds.';
  }

  @override
  String get pairCodeWrongTitle => 'Wrong\ncode.';

  @override
  String get pairCodeWrongBody =>
      'The attempt is over: the app disconnected and the watch closed pairing. If it is still open, press M on the watch. To try again, hold L again.';

  @override
  String get pairRetryAction => 'Try again';

  @override
  String get pairAbortTitle => 'Did not\npair.';

  @override
  String get pairAbortBody => 'Press M on the watch and do not confirm the code there.';

  @override
  String get pairWhyWindow => 'Pairing did not open on the watch within 2 minutes.';

  @override
  String get pairWhyPress => 'A was not pressed within 1 minute.';

  @override
  String get pairWhyRejected => 'The watch refused the attempt, or its answer did not check out.';

  @override
  String get pairWhyConnection => 'The connection to the watch failed or dropped.';

  @override
  String pairWhyStore(String chip) {
    return 'The pairing could not be saved on this device, but the watch may have saved it. To clear the watch, hold A on the 00 face and confirm $chip with A; the watch forgets all devices.';
  }

  @override
  String get pairMaybeOldKernel => 'The watch may have old software';

  @override
  String get pairOldTitle => 'Old\nsoftware.';

  @override
  String pairOldBody(String chip) {
    return 'The watch’s software is older than this app and does not know the new pairing. Hold L and A together for 5 seconds; when it shows $chip, install the software from here.';
  }

  @override
  String get pairOldAction => 'It shows bOOt';

  @override
  String get pairPairedTitle => 'Paired.';

  @override
  String get pairPairedBody => 'The watch knows this device now. The connection is being set up again; this can take a few seconds.';

  @override
  String get pairUnknownTitle => 'Pair\nagain.';

  @override
  String get pairUnknownBody => 'The watch was reset or has forgotten this device. Pair it again.';

  @override
  String get pairAuthFailBody => 'The watch did not accept this device’s key: the records on the two sides do not match. Pair it again.';

  @override
  String get pairAgainAction => 'Pair';

  @override
  String get otherWatchTitle => 'Another\nwatch.';

  @override
  String get otherWatchBody =>
      'The BLE91 watch found here is not the one this device is paired with. Bring your own watch close. To use this watch, first forget the watch in Settings.';

  @override
  String bleFaultPeerRemoved(int code) {
    return 'This device remembers an old Bluetooth pairing with the watch, but the watch has deleted it (code $code). Forget the watch in this device’s Bluetooth settings, then try again.';
  }

  @override
  String bleFaultTimeout(int code) {
    return 'The watch did not answer in time (code $code). Bring it closer.';
  }

  @override
  String bleFaultAuth(int code) {
    return 'Bluetooth encryption could not be set up (code $code). This device may remember an old pairing with the watch; forget the watch in the Bluetooth settings.';
  }

  @override
  String bleFaultRefused(int code) {
    return 'Bluetooth refused the connection (code $code). Turn Bluetooth off and on again, then try again.';
  }

  @override
  String bleFaultOther(int code) {
    return 'Bluetooth did not set up the connection (code $code).';
  }

  @override
  String get pairSyncTitle => 'Last\nstep';

  @override
  String get pairSyncBody => 'Setting the time, reading the battery.';

  @override
  String get pairDoneTitle => 'Paired.';

  @override
  String pairDoneBody(String percent, int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days days', one: '$days day');
    return 'The time is set. Battery $percent, about $_temp0 left.';
  }

  @override
  String get pairDoneBodyNoBattery => 'The time is set.';

  @override
  String pairLostBody(String chip) {
    return 'Knock on the watch glass 3 times with your finger. When it shows $chip, search again.';
  }

  @override
  String get pairLostMaybeBusy => 'It may be connected to another device';

  @override
  String get pairBusyTitle => 'Watch\nis busy.';

  @override
  String get pairBusyBody => 'The watch connects to one device at a time. Turn Bluetooth off on the other device.';

  @override
  String get pairNoWindowTitle => 'First,\n00.';

  @override
  String pairNoWindowBody(String chip) {
    return 'Each press of the bottom-left button changes the display. Stop at $chip, then hold the top-left button.';
  }

  @override
  String get pairNoWindowBoot => 'The display shows bOOt';

  @override
  String get pairBootBody => 'The watch is waiting for software. You can install it from here without pairing.';

  @override
  String get pairStockTitle => 'Ollee\nsoftware.';

  @override
  String get pairStockBody =>
      'This watch runs Ollee’s own software. BLE91’s software can be installed on it. First the watch’s board is checked; nothing on the watch changes yet.';

  @override
  String get pairStockAction => 'Check the board';

  @override
  String get pairStockCheckTitle => 'Checking.';

  @override
  String get pairStockCheckBody => 'Reading the watch’s board version. Keep the watch next to the phone.';

  @override
  String get pairStockConfirmTitle => 'Erase\nit?';

  @override
  String pairStockConfirmBody(String board) {
    return 'Board $board: BLE91 can be installed. Ollee\'s software and every setting on the watch are erased.';
  }

  @override
  String get pairStockConfirmAction => 'Erase and install';

  @override
  String get pairStockWrongTitle => 'Wrong\nboard.';

  @override
  String pairStockWrongBody(String board, String supported) {
    return 'This board is version $board. BLE91 has only been tried on $supported. Nothing was installed.';
  }

  @override
  String get pairStockInstallTitle => 'Installing.';

  @override
  String pairStockInstallBody(String percent) {
    return 'Installed: $percent. Keep the watch next to the phone and keep this app open.';
  }

  @override
  String get pairStockFailTitle => 'Didn’t\nwork.';

  @override
  String get pairStockFailBody => 'The watch hasn’t changed. Make sure it isn’t connected to another phone, then try again.';

  @override
  String a11yStepNow(int step, String name) {
    return 'Step $step of 4: $name';
  }

  @override
  String get a11yStepFind => 'find the watch';

  @override
  String get a11yStepPrepare => 'prepare the watch';

  @override
  String get a11yStepCode => 'enter the code';

  @override
  String get a11yStepSet => 'set the time';

  @override
  String get a11yStepsAllDone => 'All four steps done.';

  @override
  String a11yStepsDone(int done) {
    return '$done of 4 steps done.';
  }

  @override
  String get a11yStepsNone => 'Not started yet.';

  @override
  String get homeConnectedTitle => 'Connected.';

  @override
  String get rowTimeSync => 'Time sync';

  @override
  String get rowBattery => 'Battery';

  @override
  String get rowLostScreen => 'Lost mode';

  @override
  String get valueNoNumber => 'no number';

  @override
  String get valueNumberSaved => 'number saved';

  @override
  String get homeAddNumberAction => 'Add lost-mode number';

  @override
  String actionInstallVersion(String version) {
    return 'Install $version';
  }

  @override
  String get homeLowTitle => 'Battery\nlow.';

  @override
  String homeLowBody(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'About $days days left.',
      one: 'About $days day left.',
      zero: 'Less than a day left.',
    );
    return '$_temp0 The watch takes a CR2016 battery.';
  }

  @override
  String get homeSearchBody => 'If the watch is nearby, it connects in a few seconds.';

  @override
  String get homeOffTitle => 'Offline.';

  @override
  String get rowLastConnection => 'Last connection';

  @override
  String get rowBatteryLastRead => 'Battery, last read';

  @override
  String get rowNotConnecting => 'Not connecting?';

  @override
  String homeHelpBody(String chip) {
    return 'If the watch is with you, knock on its glass 3 times. When it shows $chip, search again. 5 knocks turn Bluetooth off.';
  }

  @override
  String get homeBtOffBody => 'Bluetooth is off on your phone. Turn it on and the watch connects on its own.';

  @override
  String get homeBootBody => 'The watch is waiting for software. The latest version is ready on your phone.';

  @override
  String get syncTitle => 'In sync.';

  @override
  String syncBody(String when) {
    return 'The watch is set to your phone’s time on every connection. Last set $when.';
  }

  @override
  String get syncAction => 'Set now';

  @override
  String get batteryBody =>
      'An estimate. Days left come from the average use over the last 4 days; the watch corrects the figure after the first battery runs out.';

  @override
  String get rowCharge => 'Level';

  @override
  String get rowVoltage => 'Voltage';

  @override
  String get rowAverageDraw => 'Average draw';

  @override
  String get upToDateTitle => 'Watch up to date.';

  @override
  String get rowLastCheck => 'Last check';

  @override
  String get actionCheckAgain => 'Check again';

  @override
  String get aboutWatchOkTitle => 'Healthy.';

  @override
  String get aboutWatchBadTitle => 'Faulty.';

  @override
  String get rowBoard => 'Board version';

  @override
  String get rowCrystal => 'Quartz crystal';

  @override
  String get rowCrashes => 'Crashes';

  @override
  String get rowStorage => 'Storage';

  @override
  String valueBytesUsed(int bytes) {
    String _temp0 = intl.Intl.pluralLogic(bytes, locale: localeName, other: '$bytes bytes used', one: '$bytes byte used');
    return '$_temp0';
  }

  @override
  String get rowKnock => 'Knock detection';

  @override
  String updateReadyTitle(String version) {
    return '$version\nis ready.';
  }

  @override
  String get updateReadyBody => 'The watch can’t be used for 2 minutes during the install. Your settings are kept.';

  @override
  String get updateRunTitle => 'Installing';

  @override
  String updateRunBody(String chip) {
    return 'Keep the watch next to your phone. It shows $chip until this finishes.';
  }

  @override
  String get updateDoneTitle => 'Installed.';

  @override
  String updateDoneBody(String version) {
    return 'The watch restarted on $version. Your settings are intact.';
  }

  @override
  String get updateFailTitle => 'Stopped\nhalfway.';

  @override
  String updateFailBody(String chip) {
    return 'The watch is not damaged; it is waiting on the $chip screen. Bring it next to your phone and install again.';
  }

  @override
  String restoreHalfwayBody(String chip) {
    return 'The watch is not damaged; it is waiting on the $chip screen. Bring it next to your phone and install Ollee\'s software again.';
  }

  @override
  String get restoreHalfwayAction => 'Install Ollee\'s software';

  @override
  String get restoreHalfwayBle91 => 'Install BLE91';

  @override
  String get actionInstallAgain => 'Install again';

  @override
  String get facesBody => 'A short press of the bottom-left button on the watch steps through these.';

  @override
  String get faceClock => 'Clock';

  @override
  String get faceAlarm => 'Alarm';

  @override
  String get faceCountdown => 'Countdown';

  @override
  String get faceSleep => 'Screen sleep';

  @override
  String get faceInfo => 'Info';

  @override
  String get format24 => '24-hour';

  @override
  String get format12 => '12-hour';

  @override
  String get rowFormat => 'Format';

  @override
  String get langTurkish => 'Turkish';

  @override
  String get langEnglish => 'English';

  @override
  String get langGerman => 'German';

  @override
  String get alarmOffTitle => 'Off.';

  @override
  String rowAlarmWithTime(String time) {
    return 'Alarm, $time';
  }

  @override
  String get rowChime => 'Hourly chime';

  @override
  String get actionChangeAlarmTime => 'Change alarm time';

  @override
  String get a11yAlarmTime => 'Alarm time';

  @override
  String get a11yCountdownTime => 'Countdown duration';

  @override
  String get unitHour => 'Hours';

  @override
  String get unitMinute => 'Minutes';

  @override
  String get unitSecond => 'Seconds';

  @override
  String get countdownBody => 'The countdown’s duration. The stopwatch has no settings.';

  @override
  String get sleepOff => 'Off';

  @override
  String get sleepNight => 'Night';

  @override
  String get sleepAlways => 'Always';

  @override
  String get sleepOffTitle => 'Off.';

  @override
  String get sleepNightTitle => 'At night.';

  @override
  String get sleepAlwaysTitle => 'Always.';

  @override
  String get valueSleepOff => 'off';

  @override
  String get valueSleepNight => 'at night';

  @override
  String get valueSleepAlways => 'always';

  @override
  String get sleepOffBody => 'The display never turns off.';

  @override
  String get sleepNightBody => 'Between 23:00 and 07:00, the display turns off when no button is pressed.';

  @override
  String get sleepAlwaysBody => 'The display turns off, day and night, when no button is pressed.';

  @override
  String get rowSleepDelay => 'Delay (s)';

  @override
  String get writeFailedInline => 'Not saved. The watch did not respond.';

  @override
  String get lostNoneTitle => 'No\nnumber.';

  @override
  String lostBody(String after) {
    return 'When on: if the watch can’t reach your phone or computer for $after, lost mode opens by itself and shows this number. It closes when the watch reconnects. Time with the watch’s Bluetooth turned off doesn’t count; if the watch restarts (battery change, update), the $after start over.';
  }

  @override
  String get actionAddNumber => 'Add number';

  @override
  String get lostSavedTitle => 'Saved.';

  @override
  String get rowNumber => 'Number';

  @override
  String get actionChangeNumber => 'Change number';

  @override
  String get numberTitle => 'Number?';

  @override
  String get numberHint => 'Digits, + and spaces only.';

  @override
  String get a11yLostNumber => 'Lost-mode number';

  @override
  String offBody(String when) {
    return 'Watch offline. Last read $when.';
  }

  @override
  String get writeFailTitle => 'Failed.';

  @override
  String get writeFailBody => 'The watch did not respond. The setting did not change.';

  @override
  String get oldFwTitle => 'Software\nis old.';

  @override
  String get oldFwBody => 'The watch’s software does not take this setting from the phone. Change it with the watch’s buttons or update the software.';

  @override
  String get actionUpdateSoftware => 'Update software';

  @override
  String get rowBackground => 'Background connection';

  @override
  String get rowUpdateCheck => 'Check for updates';

  @override
  String get rowNotifications => 'Notifications';

  @override
  String valueCountOn(int count) {
    return '$count on';
  }

  @override
  String get rowAboutApp => 'About the app';

  @override
  String get rowDeveloper => 'Developer';

  @override
  String get rowWebsite => 'Website';

  @override
  String get rowGithub => 'GitHub';

  @override
  String get actionForgetWatch => 'Forget watch';

  @override
  String notifCountTitle(int count) {
    return '$count on.';
  }

  @override
  String get notifNoneTitle => 'All off.';

  @override
  String get notifLow => 'Low battery';

  @override
  String get notifNew => 'New software';

  @override
  String get notifLost => 'Watch lost';

  @override
  String get valueCheckOff => 'update check off';

  @override
  String get aboutAppTitle => 'BLE91.';

  @override
  String get aboutAppBody =>
      'BLE91 is watch software and an app written for the Ollee Watch One board inside the F-91W. The kernel is built on the open-source ollee-mip (MIT). No account, no server, no tracking. Once a day the app looks for a new version on GitHub; you can turn this off in Settings, Connection. Thanks to Gregor Simeonov (Ollee) for the board and to ollee-mip (Gyle Bugaoan) for the kernel’s foundation.';

  @override
  String get rowFirmwareLicence => 'Watch software licence';

  @override
  String get rowLinkLog => 'Connection log';

  @override
  String get rowLicences => 'Open source licences';

  @override
  String get linkLogTitle => 'Log.';

  @override
  String get linkLogBody =>
      'Events on the link to the watch are written to a file on this device. If something goes wrong, send the file. Codes and keys are never written.';

  @override
  String get linkLogEmpty => 'Nothing yet.';

  @override
  String get actionShare => 'Share';

  @override
  String get actionShowInFinder => 'Show in Finder';

  @override
  String get forgetTitle => 'Forget\nwatch?';

  @override
  String get forgetBody =>
      'This device forgets the watch, and the watch deletes this device. The watch keeps its settings. To connect again, you pair it from the start.';

  @override
  String get forgetNoteTitle => 'Watch\nkeeps it.';

  @override
  String forgetNoteBody(String chip) {
    return 'The watch could not be reached, so it keeps this device’s record. To clear it, hold A on the 00 face and confirm $chip with A; the watch forgets all devices. When you continue, this device forgets the watch.';
  }

  @override
  String get forgetBusy => 'Deleting';

  @override
  String get a11yBackEdit => 'editing';

  @override
  String get restoreRow => 'Return to official Ollee software';

  @override
  String get restoreTitle => 'Return to the official software?';

  @override
  String get restoreBody =>
      'The watch goes back to Ollee\'s own software. BLE91, the modes and every setting on the watch are erased, and this app can no longer connect to it. To come back to BLE91, you can set the watch up again with this app.';

  @override
  String get restoreNeedFile =>
      'You can\'t go back from this device. Install BLE91 and the Ollee app on an Android phone, pair the watch there and open this page.';

  @override
  String get restoreFileRow => 'Return file';

  @override
  String get restoreReady => 'Ready';

  @override
  String get restoreMissing => 'Pick';

  @override
  String get restoreAction => 'Return to official software';

  @override
  String get restoreDoneTitle => 'The watch runs the official software';

  @override
  String get restoreDoneBody => 'Ollee\'s software is installed. When you continue, this app forgets the watch; you can use it with Ollee\'s own app.';

  @override
  String get restoreFileBad => 'This is not a return file, or it is not for this watch\'s board.';

  @override
  String get restoreOlleeRow => 'Take it from the Ollee app';

  @override
  String get restoreOlleeBusy => 'Reading';

  @override
  String get restoreNeedOllee => 'This needs Ollee\'s software. BLE91 takes it from the Ollee app on this phone and keeps a copy.';

  @override
  String get restoreOlleeNoApp => 'The Ollee app isn\'t on this phone. Install it from the Play Store, then try again. You don\'t need to open it.';

  @override
  String restoreOlleeNoMatch(String chip) {
    return 'The Ollee app has a different version. Update BLE91. If that doesn\'t help, hold L and A on the watch for 5 seconds. At $chip, install with the Ollee app.';
  }

  @override
  String get restoreOlleeFail => 'The Ollee app couldn\'t be read. Try again.';

  @override
  String get rowWatchSoftware => 'Watch software';

  @override
  String get rowInApp => 'Ready on the phone';

  @override
  String get rowAppVersion => 'App version';

  @override
  String get rowNewVersion => 'New version';

  @override
  String get rowVersions => 'Versions';

  @override
  String get rowUpdateAvailable => 'Update available';

  @override
  String valueWatchUpdate(String version) {
    return 'watch $version';
  }

  @override
  String get updateAvailableTitle => 'Update available.';

  @override
  String get valueUpdateAvailable => 'update available';

  @override
  String a11yBack(String target) {
    return 'Back: $target';
  }

  @override
  String valueDateTime(String date, String time) {
    return '$date, $time';
  }

  @override
  String get menuMain => 'Main menu';

  @override
  String get menuSecond => 'Second menu';

  @override
  String get a11yMenus => 'Watch menus';

  @override
  String get menu2EmptyBody => 'The second menu is empty.';

  @override
  String get menu2Body => 'Hold the bottom-left button on the watch to open it.';

  @override
  String get commonBack => 'Back';

  @override
  String get rowTheme => 'Theme';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get rowLanguage => 'App language';

  @override
  String get langSystem => 'Phone language';

  @override
  String get langSystemTitle => 'Same as\nphone.';

  @override
  String get languageBody => 'The watch uses this language too, day names included. For languages other than Turkish, English and German, English is used.';

  @override
  String get rowConnection => 'Connection';

  @override
  String get valueBackgroundOn => 'in the background';

  @override
  String get valueBackgroundOff => 'only while open';

  @override
  String get connBgTitle => 'Always\non.';

  @override
  String get connFgTitle => 'While\nopen.';

  @override
  String get connBgBody => 'Connects to the watch and sets the time even when the app is closed.';

  @override
  String get connFgBody => 'The watch connects only while the app is open.';

  @override
  String get menuModes => 'Modes';

  @override
  String a11yMenuFill(int used, int max) {
    return '$used of $max slots used';
  }

  @override
  String get valueFixed => 'fixed';

  @override
  String get menuPlusOne => '+1';

  @override
  String get a11yOutsideSlots => 'not counted in the menu slots';

  @override
  String get valueNotInstalled => 'not installed';

  @override
  String get modesBody => 'Every mode on the watch and every mode you can add. Tap one to choose its place.';

  @override
  String get modNotInstalledTitle => 'Not on\nthe watch.';

  @override
  String get modInstallBody => 'Choose a menu: the mode is added to the watch and goes to the end of that menu.';

  @override
  String get modBothFull => 'Both menus are full. Remove a mode from a menu first.';

  @override
  String menuFullNamed(String menu, int used, int max) {
    return '$menu is full ($used/$max). Remove a mode from it first.';
  }

  @override
  String menuFill(String menu, int used, int max) {
    return '$menu $used/$max';
  }

  @override
  String get menuAddHint => 'To add a mode, go to Modes.';

  @override
  String get addedToMain => 'Added to the main menu.';

  @override
  String get addedToSecond => 'Added to the second menu.';

  @override
  String get statusAdding => 'Adding';

  @override
  String get addPlaceFailBody => 'The mode is on the watch but did not get into the menu; it is off for now. If you try again, it is only added to the menu.';

  @override
  String get mod00MoveBody => 'The watch keeps it in the second menu from an old layout. It moves to the main menu on the next write.';

  @override
  String get lostOffTitle => 'Off.';

  @override
  String get lostOffBody => 'While it is off, the watch never shows lost mode.';

  @override
  String get lostNeedNumberBody => 'Until you enter a number, lost mode does not start, even when it is on.';

  @override
  String get lostAlwaysOnBody => 'With this watch software lost mode is always on; update the watch software to turn it off.';

  @override
  String get lostAfter36h => '36 hours';

  @override
  String get lostAfter5d => '5 days';

  @override
  String get valueLostReading => 'reading';

  @override
  String get valueLostUnknown => 'unknown';

  @override
  String get lostOnFailBody => 'The number is on the watch, but lost mode could not be turned on; it may be off. On the lost mode page, tap On.';

  @override
  String get totpOffFailBody =>
      '2FA codes are off or stopped on the watch, so the account was not added. If off, pick a menu under Place on the 2FA codes page; if stopped, restart it on the same page. Then try again.';

  @override
  String get menuMode => 'Mode';

  @override
  String a11yMoveUp(String label) {
    return 'Move up: $label';
  }

  @override
  String a11yMoveDown(String label) {
    return 'Move down: $label';
  }

  @override
  String a11yPosition(String label, int position) {
    return '$label, position $position';
  }

  @override
  String get menuEditHint => 'To reorder, hold the lines at the start of a row and drag.';

  @override
  String get actionRemoveFromMenu => 'Remove from menu';

  @override
  String a11yRemoveFromMenu(String label) {
    return 'Remove from menu: $label';
  }

  @override
  String a11yDragHandle(String label) {
    return 'Drag to move: $label';
  }

  @override
  String a11yRemovedFromMenu(String label) {
    return 'Removed from menu: $label';
  }

  @override
  String a11yRowValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get valueInMain => 'main menu';

  @override
  String get valueInSecond => 'second menu';

  @override
  String get valueWhenLost => 'when lost';

  @override
  String get modMainTitle => 'Main\nmenu.';

  @override
  String get modSecondTitle => 'Second\nmenu.';

  @override
  String get modOffTitle => 'Off.';

  @override
  String get modOffBody =>
      'Installed on the watch with its settings saved, but in no menu; it does not run and takes no menu slot. Add it to a menu and it carries on where it left off.';

  @override
  String get modOffAlarmBody =>
      'Its settings are saved on the watch, but it is in no menu; alarms and the hourly chime do not ring, and their icons on the watch go off. The alarm times are kept; add it to a menu and they ring again. It takes no menu slot.';

  @override
  String get modOffAlarmOldBody =>
      'Its settings are saved on the watch and it is in no menu, but alarms and the hourly chime keep sounding. It takes no menu slot.';

  @override
  String get modOffCountdownBody =>
      'Its settings are saved on the watch, but it is in no menu; the stopwatch and countdown are paused, not reset. They carry on where they left off once ST is back in a menu. While it is off, the app cannot start them either. It takes no menu slot.';

  @override
  String get modOffCountdownOldBody =>
      'Its settings are saved on the watch and it is in no menu, but the stopwatch and countdown keep running. It takes no menu slot.';

  @override
  String get modOffFindBody => 'While it is off, the left-behind alert does not work.';

  @override
  String get runStOffInline => 'The countdown face is off: the stopwatch and countdown cannot start. Add it to a menu first.';

  @override
  String get valueStopped => 'stopped';

  @override
  String get modStoppedTitle => 'Stopped.';

  @override
  String get modStoppedBody =>
      'The mode crashed or got damaged on the watch; the watch stopped it, so it does not run. You can restart it or remove it from the watch.';

  @override
  String get modStoppedMenuBody => 'It keeps its place in the menu and still counts as a slot; it looks faded there.';

  @override
  String get actionRestart => 'Restart';

  @override
  String get modFaultUid => 'This mode is already installed on the watch; the list was refreshed, so you can try again.';

  @override
  String get modFaultStore =>
      'The watch storage could not take this mode (no room left, or it cannot be read); remove another mode from the watch and try again.';

  @override
  String get modFaultNoSlot => 'There is no room left on the watch for another mode; remove a mode from the watch and try again.';

  @override
  String get modFaultUnverified => 'Could not verify that the mode on the watch is this one; for safety no key was sent and nothing was removed.';

  @override
  String get modLostTitle => 'When lost.';

  @override
  String get modClockBody => 'The clock face is the first screen of the main menu; it cannot be moved.';

  @override
  String get modKeepBody => 'Fixed in the main menu: it cannot be turned off or moved to the second menu; the phone pairs with the watch from here.';

  @override
  String modLostBody(String after) {
    return 'It is not in a menu; when on, it appears by itself if the watch can’t reach your phone or computer for $after.';
  }

  @override
  String get rowPlace => 'Place';

  @override
  String get rowModeSettings => 'Mode settings';

  @override
  String get actionRemoveFromWatch => 'Remove from watch';

  @override
  String get removeModeTitle => 'Remove\nmode?';

  @override
  String get removeModeBody => 'The mode is deleted from the watch. You can install it again from Modes.';

  @override
  String get actionPickFile => 'Install from file';

  @override
  String get updateRejectedBody => 'The watch refused this software. Nothing on it changed.';

  @override
  String get updateFileBadBody => 'These files aren’t BLE91 software, or they don’t fit this watch.';

  @override
  String get modeFind => 'Phone - laptop';

  @override
  String get mode2fa => '2FA codes';

  @override
  String get modeHttp => 'Phone requests';

  @override
  String get modeHa => 'Home Assistant';

  @override
  String get modeBall => 'Decision ball';

  @override
  String get findTitle => 'Find\nthe phone.';

  @override
  String findBody(String chip) {
    return 'On the watch, press A on the $chip face: the phone rings right away with its call ringtone, even on silent. Press again to stop it.';
  }

  @override
  String get rowLeftBehind => 'Left-behind alert';

  @override
  String get rowLeftBehindAfter => 'Alert after (min)';

  @override
  String findLeftBody(int minutes) {
    return 'If the link drops for $minutes minutes, the watch beeps twice.';
  }

  @override
  String get ringTitle => 'Ringing.';

  @override
  String get ringBody => 'The watch is looking for the phone. Stop it once you find it.';

  @override
  String get actionStopRing => 'Stop';

  @override
  String get totpNoneTitle => 'No\naccounts.';

  @override
  String totpCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count accounts.', one: '$count account.');
    return '$_temp0';
  }

  @override
  String get totpBody => 'The watch works out the code itself, no phone needed. The key goes to the watch and isn’t kept on the phone.';

  @override
  String totpKeysBody(String chip) {
    return 'On the $chip face the watch shows the account name. A goes to the next account, L shows the code, L again goes back to the names; while the code is shown, A does nothing. The code closes when you leave the face; M always goes to the next mode.';
  }

  @override
  String get actionAddAccount => 'Add account';

  @override
  String get totpKeyTitle => 'Key?';

  @override
  String get totpKeyHint => 'Paste the key the site gives you in its 2FA settings.';

  @override
  String get a11yTotpKey => '2FA key';

  @override
  String get totpLabelTitle => 'Name on\nwatch?';

  @override
  String get totpLabelHint => 'Shown on the watch as the account’s name: up to 6 letters, digits or dashes.';

  @override
  String get a11yTotpLabel => 'Name on watch';

  @override
  String a11yTotpPreview(String name) {
    return 'On the watch: $name';
  }

  @override
  String totpNameOdd(String letters) {
    return 'May look different on the watch: $letters. In the 1st and 3rd place, the top and bottom bars light up together.';
  }

  @override
  String get totpAccountBody => 'The code changes every 30 seconds. It stays right because the watch takes its time from the phone.';

  @override
  String get rowWatchName => 'Name on watch';

  @override
  String get rowAdded => 'Added';

  @override
  String get actionDeleteFromWatch => 'Delete from watch';

  @override
  String get actionRenameOnWatch => 'Change name on watch';

  @override
  String get totpRenameTitle => 'New name?';

  @override
  String get totpRenameHint => 'Only the name shown on the watch changes; the key stays on the watch. Up to 6 letters, digits or dashes.';

  @override
  String get totpDeleteTitle => 'Delete\naccount?';

  @override
  String get totpDeleteBody => 'The key is deleted from the watch, and the phone has no copy. To add it again you need a new key from the site.';

  @override
  String get httpNoneTitle => 'Empty.';

  @override
  String httpCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count requests.', one: '$count request.');
    return '$_temp0';
  }

  @override
  String httpBody(String chip) {
    return 'On the $chip face, a press goes to the phone; the phone sends the request and writes the result to the watch. The phone must be connected.';
  }

  @override
  String get keyA => 'A';

  @override
  String get keyALong => 'A long';

  @override
  String get keyL => 'L';

  @override
  String get keyLLong => 'L long';

  @override
  String get valueEmpty => 'empty';

  @override
  String get httpEditTitle => 'Request?';

  @override
  String get httpEditHint => 'Type the address. The watch shows the first 6 characters of the result.';

  @override
  String get a11yHttpUrl => 'Request address';

  @override
  String get rowMethod => 'Method';

  @override
  String get rowOnWatch => 'On the watch';

  @override
  String get httpShowCode => 'Code';

  @override
  String get httpShowReply => 'Reply';

  @override
  String get actionSave => 'Save';

  @override
  String get actionClearButton => 'Clear this key';

  @override
  String get haReadyTitle => 'Ready.';

  @override
  String get haNoKeyTitle => 'No key\nyet.';

  @override
  String get haBody =>
      'The watch broadcasts to Home Assistant without the phone: single, double and long presses on A and L. Add it in Home Assistant as a BTHome device.';

  @override
  String get rowDevice => 'Device';

  @override
  String get rowKey => 'Key';

  @override
  String get actionMakeKey => 'Create a key';

  @override
  String get haKeyTitle => 'Key.';

  @override
  String get haKeyBody => 'Home Assistant asks for this key when you add the device. Don’t share it.';

  @override
  String get actionCopy => 'Copy';

  @override
  String get a11yCopied => 'Copied.';

  @override
  String get actionNewKey => 'Create a new key';

  @override
  String get haNewTitle => 'New\nkey?';

  @override
  String get haNewBody => 'The old key stops working; you’ll need to enter the new one in Home Assistant.';

  @override
  String get ballTitle => 'Ask.';

  @override
  String ballBody(String chip) {
    return 'Ask your question silently, then press A on the $chip face. The watch shows one of five answers.';
  }

  @override
  String get ballYes => 'yes';

  @override
  String get ballNo => 'no';

  @override
  String get ballHalf => 'fifty-fifty';

  @override
  String get ballSure => 'for sure';

  @override
  String get ballSoon => 'soon';

  @override
  String get rowScreenTexts => 'Screen texts';

  @override
  String get textsTitle => 'Screen\ntexts';

  @override
  String valueTexts(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count texts', one: '$count text');
    return '$_temp0';
  }

  @override
  String valueTextsChanged(int count) {
    return '$count changed';
  }

  @override
  String get textChanged => 'changed';

  @override
  String get groupDaysTr => 'Turkish day names';

  @override
  String get groupDaysEn => 'English day names';

  @override
  String get groupDaysDe => 'German day names';

  @override
  String get groupTopLeft => 'Top left';

  @override
  String get groupMainLine => 'Main line';

  @override
  String get groupBluetooth => 'Bluetooth';

  @override
  String get txtModeName => 'Mode name';

  @override
  String get txtStopwatch => 'Stopwatch';

  @override
  String get txtSleepOff => 'Sleep off';

  @override
  String get txtSleepNight => 'Night sleep';

  @override
  String get txtSleepAlways => 'Always sleep';

  @override
  String get txtDaysMark => 'Days-left mark';

  @override
  String get txtDaysUnknown => 'Days left unknown';

  @override
  String get txtSeconds => 'Seconds';

  @override
  String get txtMark => 'Mark';

  @override
  String get txtPairOpen => 'Pairing open';

  @override
  String get txtBtOn => 'Turned on';

  @override
  String get txtBtOff => 'Turned off';

  @override
  String get txtPairFail => 'Pairing failed';

  @override
  String get txtLost => 'Lost';

  @override
  String get txtMessage => 'Message';

  @override
  String get txtPhoneLinked => 'Phone connected';

  @override
  String get txtNoPhone => 'No phone';

  @override
  String get txtRinging => 'Ringing';

  @override
  String get txtBluetoothOff => 'Bluetooth off';

  @override
  String get txtAlertOn => 'Alert on';

  @override
  String get txtAlertOff => 'Alert off';

  @override
  String get txtNoAccounts => 'No accounts';

  @override
  String get txtTimeNotSet => 'Time not set';

  @override
  String get txtWaiting => 'Waiting';

  @override
  String get txtSent => 'Sent';

  @override
  String get txtNoReply => 'No reply';

  @override
  String get txtNoKey => 'No key';

  @override
  String get txtReady => 'Ready';

  @override
  String get txtNotSent => 'Not sent';

  @override
  String get txtYes => 'Yes';

  @override
  String get txtNo => 'No';

  @override
  String get txtHalf => 'Fifty-fifty';

  @override
  String get txtSure => 'For sure';

  @override
  String get txtSoon => 'Soon';

  @override
  String get placeTopLeft => 'The two top-left digits';

  @override
  String get placeMainLine => 'All six main-line digits';

  @override
  String placeMainOne(int digit) {
    return 'Main line, digit $digit';
  }

  @override
  String placeMainTwo(int first, int second) {
    return 'Main line, digits $first and $second';
  }

  @override
  String get editTextHint => 'Tap a line to turn it on or off.';

  @override
  String get tieMiddle => 'The middle vertical line looks like two pieces but is one wire.';

  @override
  String get tieSecond => 'On the second digit, the two right verticals are one wire, and so are the two left ones: they light in pairs.';

  @override
  String tieTopBottomOne(int digit) {
    return 'On digit $digit, the top and bottom lines are one wire: when one lights, so does the other.';
  }

  @override
  String tieTopBottomTwo(int first, int second) {
    return 'On digits $first and $second, the top and bottom lines are one wire: when one lights, so does the other.';
  }

  @override
  String get rowStartFromLetters => 'Start from letters';

  @override
  String get actionReset => 'Reset';

  @override
  String get actionShowOnWatch => 'Show on watch';

  @override
  String get statusShowingOnWatch => 'Showing on watch';

  @override
  String get readCustom => 'custom';

  @override
  String get readBlank => 'blank';

  @override
  String get a11yPrevText => 'Previous text';

  @override
  String get a11yNextText => 'Next text';

  @override
  String a11yTextPlace(String place) {
    return 'Place on the watch: $place';
  }

  @override
  String a11yDigit(int digit) {
    return 'Digit $digit';
  }

  @override
  String a11yWire(int digit, String wire) {
    return 'Digit $digit, $wire';
  }

  @override
  String get segTop => 'top';

  @override
  String get segUpperRight => 'upper right';

  @override
  String get segLowerRight => 'lower right';

  @override
  String get segBottom => 'bottom';

  @override
  String get segLowerLeft => 'lower left';

  @override
  String get segUpperLeft => 'upper left';

  @override
  String get segMiddle => 'middle';

  @override
  String get segMiddleVertical => 'middle vertical';

  @override
  String get segDot => 'dot';

  @override
  String get segRightPair => 'both right verticals';

  @override
  String get segLeftPair => 'both left verticals';

  @override
  String get segTopBottom => 'top and bottom';

  @override
  String get segTopBottomMiddle => 'top, bottom and middle';

  @override
  String get textsNoneFree => 'No room left on the watch: up to 32 texts can be changed.';

  @override
  String get rowMacLock => 'Mac lock';

  @override
  String get macLockTitle => 'Lock\nthe Mac.';

  @override
  String get macLockBody => 'Works while the watch is connected to this Mac, even with the window closed. It only locks; unlocking still needs your password.';

  @override
  String get macLockAwayBody => 'Locks the moment the connection to the watch drops, even while you are using the Mac. Signal strength doesn\'t matter.';

  @override
  String get rowMacLockFind => 'Lock from watch';

  @override
  String get rowMacLockAway => 'Lock when disconnected';

  @override
  String get actionLockNow => 'Lock now';

  @override
  String findBodyMac(String chip) {
    return 'On the watch, press A on the $chip face: the Mac locks right away.';
  }

  @override
  String findBodyMacOff(String chip) {
    return 'Lock from watch is off: pressing A on the $chip face does nothing on the Mac. To turn it on, go to Settings > Mac lock.';
  }

  @override
  String get alarmDaily => 'every day';

  @override
  String get alarmWeekdays => 'weekdays';

  @override
  String get alarmWeekend => 'weekend';

  @override
  String get alarmOnce => 'once';

  @override
  String alarmsBody(String chip) {
    return 'The alarm marked $chip can also be set with the watch buttons.';
  }

  @override
  String alarmNext(String day) {
    return 'Next alarm: $day.';
  }

  @override
  String get alarmEditBody => 'With no day selected, it rings once.';

  @override
  String get alarmSnoozeBody => 'While it rings, the top-left button snoozes for 5 minutes; the other buttons stop it.';

  @override
  String get rowDays => 'Days';

  @override
  String get rowTune => 'Rhythm';

  @override
  String get tuneClassic => 'Classic';

  @override
  String get tuneSlow => 'Slow';

  @override
  String get tuneFast => 'Fast';

  @override
  String get tuneRising => 'Rising';

  @override
  String get rowSnooze => 'Snooze';

  @override
  String get actionPlayOnWatch => 'Play on watch';

  @override
  String get actionAddAlarm => 'Add alarm';

  @override
  String get actionDeleteAlarm => 'Delete alarm';

  @override
  String a11yAlarmOnOff(String time) {
    return 'Alarm $time';
  }

  @override
  String get optAuto => 'Automatic';

  @override
  String get optManual => 'By hand';

  @override
  String get actionSetTime => 'Set the time by hand';

  @override
  String get timeManualTitle => 'By hand.';

  @override
  String get timeManualBody => 'Connecting does not change the time. If you set a different time, 2FA codes stop working.';

  @override
  String timeSetBody(String date) {
    return '$date. Saving turns automatic setting off.';
  }

  @override
  String get unitDay => 'Day';

  @override
  String get unitMonth => 'Month';

  @override
  String get unitYear => 'Year';

  @override
  String get rowStopwatch => 'Stopwatch';

  @override
  String get rowPresets => 'Presets (min)';

  @override
  String get runStart => 'Start';

  @override
  String get runPause => 'Pause';

  @override
  String get runStop => 'Stop';

  @override
  String get runReset => 'Reset';

  @override
  String menuOffBody(String when) {
    return 'Watch offline (last read $when); bring it close to reorder or remove.';
  }

  @override
  String modesOffBody(String when) {
    return 'Watch offline (last read $when); bring it close to install a mode or change its place.';
  }

  @override
  String get ownerAdd => 'Add owner';

  @override
  String get ownerEmptyTitle => 'Owner?';

  @override
  String get ownerFoundTitle => 'Has an\nowner.';

  @override
  String get ownerFieldName => 'Name';

  @override
  String get ownerFieldMail => 'Email';

  @override
  String get ownerFieldPhone => 'Phone';

  @override
  String get ownerBody =>
      'So whoever finds your watch can reach you if you lose it. What you write is stored on the watch; anyone who connects to it with the BLE91 app can see it. Only write what you want to show.';

  @override
  String get ownerClearBody => 'To delete, empty the field and save to the watch.';

  @override
  String get ownerFoundBody => 'If you found it, let the owner know.';

  @override
  String get ownerMineAction => 'This watch is mine';

  @override
  String get ownerBadChar => 'The watch does not accept a character in this field (| or an invisible control or direction character); delete it.';

  @override
  String get ownerFaultInvalid => 'The watch did not accept a field: it has an invalid character or is too long. Fields not saved are unchanged.';

  @override
  String get ownerFaultStore => 'No room on the watch; the card could not be saved. Fields not saved are unchanged.';

  @override
  String a11yOwnerCard(String lines) {
    return 'Owner, $lines. Edit';
  }

  @override
  String a11yOwnerCardOff(String lines) {
    return 'Owner, $lines';
  }

  @override
  String get a11yOwnerFound => 'Owner of this watch';

  @override
  String get importRow => 'Add mode from file';

  @override
  String foreignModeFallback(int slot) {
    return 'Mode $slot';
  }

  @override
  String get modStarLegend => '* Another author\'s mode.';

  @override
  String a11yForeignMode(String name) {
    return 'Mode added from a file: $name';
  }

  @override
  String get valueNoAuthor => '--';

  @override
  String get authorKnown => 'You have installed a mode by this author before.';

  @override
  String get authorNew => 'New author. Compare the fingerprint with the one the author published.';

  @override
  String get authorChanged => 'Warning: the author of this mode has changed.';

  @override
  String authorNameChanged(String oldName, String newName) {
    return 'This author\'s name has changed: $newName instead of $oldName.';
  }

  @override
  String authorNameTaken(String name) {
    return 'Warning: you have installed a different fingerprint under the name $name before.';
  }

  @override
  String get importReservedName => 'This file uses the name BLE91; it will not be installed.';

  @override
  String get importUpdateNote => 'A new version of the one on the watch; its settings are kept.';

  @override
  String get importWatchFpLabel => 'Fingerprint you will see on the watch';

  @override
  String get importFullFpLabel => 'Full fingerprint';

  @override
  String get rowSize => 'Size';

  @override
  String valueKilobytes(String value) {
    return '$value KB';
  }

  @override
  String get importRejectTitle => 'Not\naccepted.';

  @override
  String get importBadFile => 'This is not a mode file.';

  @override
  String get importBadDamaged => 'The file is damaged or has been changed.';

  @override
  String get importBadSize => 'The file is damaged or too large for the watch.';

  @override
  String get importBadApi => 'This mode is not compatible with the software version on the watch.';

  @override
  String get importBadKey => 'The author details in the file are not valid.';

  @override
  String get importBadUid => 'This file uses the ID number of one of BLE91’s own modes; for safety it is not installed.';

  @override
  String get importSameIdOther => 'Another mode on the watch uses the same number. Remove it first.';

  @override
  String get importListBroken => 'The mode list on the watch looks damaged; for safety nothing is installed. Reconnect and try again.';

  @override
  String get importSameVersion => 'This version is already on the watch.';

  @override
  String get importOldFw => 'Update the watch software first.';

  @override
  String get importRefused => 'The watch did not accept this mode. Nothing on the watch changed.';

  @override
  String get actionPickOtherFile => 'Choose another file';

  @override
  String get importWaitTitle => 'Confirm\non watch.';

  @override
  String get importWaitBody => 'Compare the fingerprint on the watch. If it matches, press A; if not, press L.';

  @override
  String valueSecondsLeft(int seconds) {
    return '$seconds s';
  }

  @override
  String a11yTimeLeft(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(seconds, locale: localeName, other: '$seconds seconds', one: '$seconds second');
    return '$_temp0 left';
  }

  @override
  String get importNotInstalledTitle => 'Not installed.';

  @override
  String get importCancelled => 'You pressed L on the watch, or time ran out. Nothing on the watch changed.';

  @override
  String get importBusyTitle => 'Watch\nbusy.';

  @override
  String get importBusy => 'You pressed L on the watch, so it will not take a new mode for 1 minute. Try again in a minute.';

  @override
  String importBusySeconds(int seconds) {
    return 'You pressed L on the watch, so it will not take a new mode for 1 minute. Try again in about $seconds s.';
  }

  @override
  String get importBusyWaiting => 'Another mode is waiting for approval or being installed on the watch. Try again once it has finished.';

  @override
  String get importLostTitle => 'Disconnected.';

  @override
  String get importLostBody => 'If you press A on the watch, the mode is still installed. If not, it is not. Check the result in Modes.';

  @override
  String get importLostEarlyBody => 'The mode was not installed. Try again after reconnecting.';

  @override
  String get importUpdated => 'New version installed.';

  @override
  String get importUnplaced => 'The mode is installed but did not get into the menu; it is off for now. Choose a menu under Place.';

  @override
  String get foreignBody => 'It has no settings in the app.';

  @override
  String get rowFingerprint => 'Fingerprint';

  @override
  String get foreignNoInfo19 => 'Its name and fingerprint appear once the watch software is updated.';

  @override
  String get removeForeignBody => 'The mode is deleted from the watch. To install it again, you need its file.';

  @override
  String get importOlder => 'A newer version of this mode is already on the watch.';

  @override
  String get modSummaryClock => 'Shows the day, date and time to the second. The time corrects itself when the watch connects to your phone.';

  @override
  String get modSummaryAlarm => 'Set up to six alarms from the app, each with its own days, rhythm and snooze. The hourly chime is turned on here too.';

  @override
  String get modSummaryCountdown => 'The stopwatch times laps. The countdown beeps and lights up when the time is up. Both keep running on other screens.';

  @override
  String get modSummarySleep =>
      'Shows the battery’s remaining days and voltage. Set screen sleep here to save battery. Hold L to open pairing for a new phone or computer (bL OPEn).';

  @override
  String get modSummaryLost => 'If the watch can’t reach your phone or computer for 36 hours, it shows your number so whoever finds it can call you.';

  @override
  String get modSummaryFind => 'Press A to ring your phone or, on a Mac, lock it. The watch beeps if you leave your phone behind; hold L to turn that on.';

  @override
  String get modSummary2fa => 'The watch makes and shows 2FA codes itself, for up to 6 accounts. The secret key stays on the watch; no phone needed.';

  @override
  String get modSummaryHttp =>
      'Press a button and the connected phone or Mac calls a web address, for example to turn on a light. The reply shows on the watch.';

  @override
  String get modSummaryHa =>
      'Watch buttons control lights and devices over Bluetooth; Home Assistant or a home receiver gets the encrypted signal. No phone needed.';

  @override
  String get modSummaryBall => 'Think of a question and press A: the watch shows one of five answers at random. A game for when you can’t decide.';

  @override
  String get modNoAbout => 'The author has not added a description for this mode.';

  @override
  String get rowAuthorName => 'Author name';

  @override
  String get rowGithubName => 'GitHub name';

  @override
  String get rowModVersion => 'Version';

  @override
  String get authorNameNote => 'The name is written by the author and is not checked. The fingerprint is what you can trust.';

  @override
  String get authorGithubNote => 'Compare the full fingerprint with the one on the author’s GitHub page.';

  @override
  String authorNameChangedTaken(String oldName, String newName) {
    return 'Warning: this author changed their name from $oldName to $newName. You have installed a different fingerprint under this name before.';
  }

  @override
  String get importManifestIgnored => 'The mode details in the file could not be read and were ignored. The mode can still be installed.';

  @override
  String get rowSource => 'Source';

  @override
  String get valueSourceFile => 'File';

  @override
  String get valueSourceBundled => 'BLE91 update';

  @override
  String get rowNewerVersion => 'New version available';

  @override
  String get modKeysTitle => 'What it does on the watch';

  @override
  String a11yBundledMode(String name) {
    return 'Mode that came with the app: $name';
  }

  @override
  String get foreignSettingsRow => 'Settings';

  @override
  String get foreignSettingsTitle => 'Settings.';

  @override
  String get foreignSettingsNote => 'These settings are stored unencrypted on the watch and go only to this mod.';

  @override
  String get foreignSettingsBusy => 'The watch isn\'t writing right now; it will try again shortly.';

  @override
  String get foreignSettingsFull => 'This mod\'s space on the watch is full; the settings weren\'t written.';

  @override
  String get foreignSettingsOld => 'Update the watch software first to use settings.';

  @override
  String get modAboutRow => 'About this mod';

  @override
  String get importSendTitle => 'Sending\nto watch';

  @override
  String get importSendBody => 'Not installed yet; it installs once you confirm on the watch.';

  @override
  String get importSendBodyApproved => 'You confirmed on the watch. The mode installs when sending finishes.';

  @override
  String get importLostSentBody => 'Sending had finished, so the mode may be installed. Check the result in Modes.';

  @override
  String get rowWatchLight => 'Watch light';

  @override
  String get lightTitle => 'Light.';

  @override
  String get lightBody =>
      'When you press L, the watch light shines for this long and in this colour. To keep it on, hold M and press L; do the same to turn it off.';

  @override
  String get rowLightDuration => 'Duration';

  @override
  String get rowLightColor => 'Colour';

  @override
  String valueLight(int seconds, String color) {
    return '$seconds s, $color';
  }

  @override
  String get lightOld => 'Update the watch software first to set the light.';

  @override
  String get colorGreen => 'Green';

  @override
  String get colorBlue => 'Blue';

  @override
  String get colorRed => 'Red';

  @override
  String get colorYellow => 'Yellow';

  @override
  String get colorCyan => 'Cyan';

  @override
  String get colorPurple => 'Purple';

  @override
  String get colorWhite => 'White';

  @override
  String valueAppUpdate(String version) {
    return 'app $version';
  }

  @override
  String get actionUpdateApp => 'Update the app';

  @override
  String get statusChecking => 'Checking';

  @override
  String get appCheckFail => 'Could not get the version information. Check your internet connection.';

  @override
  String appUpdateBody(String size) {
    return 'The new app is downloaded from GitHub ($size MB) and verified before it is installed. New watch software, if there is any, comes inside it.';
  }

  @override
  String get appUpdateMacBody => 'Download the new version from the download page, quit the app and replace the old one. Your settings are kept.';

  @override
  String get appUpdateIosBody => 'The iPhone version is installed from a computer. Update the source code there and install the app again.';

  @override
  String get actionDownload => 'Download';

  @override
  String get actionOpenDownloads => 'Open download page';

  @override
  String get appDownTitle => 'Downloading';

  @override
  String get appDownBody => 'Keep the app open until this finishes.';

  @override
  String get appInstTitle => 'Downloaded.';

  @override
  String get appInstBody =>
      'Android asks you to confirm. The first time, you also allow BLE91 to install apps. The app closes during the installation. If it does not come back, open it again. Your settings are kept.';

  @override
  String get actionInstallApp => 'Install the app';

  @override
  String get appFailNet => 'The download did not finish. Check your internet connection and try again.';

  @override
  String get appFailFile => 'The downloaded file could not be verified and was deleted. Nothing was installed.';

  @override
  String get appFailSpace => 'There is not enough space on the phone. Free some space and try again.';

  @override
  String get appFailInstall => 'Android did not install this file. Your app has not changed.';

  @override
  String get actionOpenStore => 'Open Play Store';

  @override
  String get pairNoCopyTitle => 'No way\nback yet.';

  @override
  String get pairNoCopyBody =>
      'The watch has not been erased yet. To be able to go back to Ollee, first install the Ollee app on this phone. BLE91 takes a copy from it; you don\'t need to open it.';

  @override
  String get pairNoCopyFail => 'The watch has not been erased yet. The Ollee app couldn\'t be read, so there is no copy for the way back.';

  @override
  String pairNoCopyOther(String chip) {
    return 'The watch is not erased yet. The Ollee app has a different version from the one BLE91 knows, so there is no copy. The way back is then the Ollee app, while the watch shows $chip.';
  }

  @override
  String get pairNoCopyGoOn => 'Go on without a copy';

  @override
  String get pairCopyReady => 'The copy for going back to Ollee is ready.';

  @override
  String get pairCopyNone => 'There is no copy for the way back.';

  @override
  String get pairCopyOtherDevice => 'You can\'t go back to Ollee from this device. That needs an Android phone with the Ollee app.';
}

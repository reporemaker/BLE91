// Lisans sayfası (Görev 10.11): BLE91 ve ollee-mip metinleri depodaki dosyaların birebir kopyası (ollee-mip Ollee'nin değil).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/licences.dart';

void main() {
  test('kBle91Licence = ollee-watch/LICENSE', () {
    expect(kBle91Licence, File('../LICENSE').readAsStringSync());
    expect(kBle91Licence, contains('Copyright (c) 2026 Emek Ulaş'));
  });

  test('kOlleeMipLicence = watch/firmware/src/LICENSE.ollee-mip', () {
    expect(kOlleeMipLicence, File('../watch/firmware/src/LICENSE.ollee-mip').readAsStringSync());
    expect(kOlleeMipLicence, contains('Gyle Bugaoan'));
    expect(kOlleeMipLicence, isNot(contains('Ollee Watch')));
  });
}

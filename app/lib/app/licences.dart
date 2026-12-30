/// Uygulamanın lisans sayfasına (Ayarlar > Uygulama hakkında > Açık kaynak lisansları) giren BLE91 ve çekirdeğin temeli
/// ollee-mip lisansları (Faz 10). Metinler depodaki dosyaların birebir kopyasıdır: LICENSE ve
/// watch/firmware/src/LICENSE.ollee-mip (test/licences_test.dart karşılaştırır). ollee-mip Ollee'nin değildir.
library;

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;

const kBle91Licence = '''MIT License

Copyright (c) 2026 Emek Ulaş

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
''';

/// LICENSE'ın dışındaki kaynaklar (README "License and thanks"); lisans sayfasında BLE91 metninin altında durur.
const kBle91Notice = '''The watch kernel builds on ollee-mip (MIT, Copyright (c) 2026 Gyle Bugaoan),
see watch/firmware/src/LICENSE.ollee-mip. ST's code (fetched by
watch/firmware/src/deps.sh) and the files in watch/firmware/src/port/
adapted from it remain under STMicroelectronics' licence terms.

The app includes the official watch software of Ollee (HW 01.05.00,
FW 00.01.11), unmodified, to return the watch to it. It belongs to Ollee and
is not covered by the MIT License.
''';

const kOlleeMipLicence = '''MIT License

Copyright (c) 2026 Gyle Bugaoan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

ST's code (fetched by firmware/deps.sh) and the files in firmware/port/ adapted
from it remain under STMicroelectronics' licence terms.
''';

/// Lisans sayfasına BLE91 ve ollee-mip girer (paket adları çevrilmez).
void registerAppLicences() {
  LicenseRegistry.addLicense(() => Stream.value(const LicenseEntryWithLineBreaks(['BLE91'], '$kBle91Licence\n$kBle91Notice')));
  LicenseRegistry.addLicense(() => Stream.value(const LicenseEntryWithLineBreaks(['ollee-mip'], kOlleeMipLicence)));
}

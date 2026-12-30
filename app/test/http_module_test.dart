// Ht: telefonun yaptığı istek ve saate giden yazı. Yerel bir sunucuyla, saatsiz.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';

void main() {
  test('yanıttan saat yazısı', () {
    expect(AppState.watchText('  OK\n'), 'OK');
    expect(AppState.watchText('{"state": "on"}'), '{"stat');
    expect(AppState.watchText('çok iyi'), 'ok iyi');
    expect(AppState.watchText('   '), '----');
  });

  test('istek: durum kodu ya da yanıt', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) {
      r.response.statusCode = r.method == 'POST' ? 201 : 200;
      r.response.write('  ON  ');
      r.response.close();
    });
    final u = 'http://127.0.0.1:${srv.port}/x';
    expect(await AppState.httpResult(HttpButton(url: u)), '200');
    expect(await AppState.httpResult(HttpButton(url: u, post: true)), '201');
    expect(await AppState.httpResult(HttpButton(url: u, reply: true)), 'ON');
    await srv.close(force: true);
    expect(await AppState.httpResult(HttpButton(url: u)), 'Err'); // sunucu yok
  });
}

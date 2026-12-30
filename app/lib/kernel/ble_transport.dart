/// Saatle Bluetooth konuşmasının ince katmanı: KernelLink yalnız bunu kullanır. Gerçeği [UniversalBleTransport]
/// (bugünkü UniversalBle çağrılarının aynısı, davranış değişmedi); testte sahte saat bunun yerine geçer.
library;

import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import 'ble_fault.dart';
import 'ble_scan.dart';

const String kNusService = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';
const String kNusRx = '6e400002-b5a3-f393-e0a9-e50e24dcca9e'; // telefon yazar
const String kNusTx = '6e400003-b5a3-f393-e0a9-e50e24dcca9e'; // saat bildirir

abstract class BleTransport {
  /// Bağlanır. [autoConnect]: Android'in bekleyen bağlantısı (saat görünür görünmez bağlanır).
  Future<void> connect(String id, {required Duration timeout, bool autoConnect = false});

  Future<void> disconnect(String id);

  /// Bağlantı durumu: false gelirse bağlantı koptu.
  Stream<bool> connectionStream(String id);

  Future<void> discoverServices(String id);

  /// Anlaşılan MTU'yu döner.
  Future<int> requestMtu(String id, int mtu);

  /// Saatin bildirimleri (NUS TX), ham bayt.
  Stream<Uint8List> notifications(String id);

  /// Bildirimleri açar (NUS TX).
  Future<void> subscribe(String id);

  /// Saate tek yazma (NUS RX, cevaplı).
  Future<void> write(String id, Uint8List data, {Duration? timeout});

  /// Taramada çekirdek adıyla görünen ilk saat ([only] verilirse yalnız o kimlik); süre dolarsa null.
  /// [fallback]: [only] süre boyunca görünmezse, bu sürede görülen başka bir çekirdek adlı saat döner (adres değişmiş
  /// olabilir; çağıran wid ile doğrular).
  Future<String?> findKernel(String? only, Duration timeout, {bool fallback = false});

  /// [id]'ye son bağlanma denemesinin (ya da bağlantının) işletim sistemi hatası; yoksa null. Ekran gerçek sebebi
  /// söylesin diye (5.4); bağlantı mantığı buna bakmaz.
  BleFault? faultOf(String id);
}

class UniversalBleTransport implements BleTransport {
  const UniversalBleTransport();

  @override
  Future<void> connect(String id, {required Duration timeout, bool autoConnect = false}) {
    trackBleFaults(id); // önceki denemenin hatası silinir; bu denemenin hata kodu bağlantı olayından saklanır
    return UniversalBle.connect(id, timeout: timeout, autoConnect: autoConnect);
  }

  @override
  BleFault? faultOf(String id) => bleFaultOf(id);

  @override
  Future<void> disconnect(String id) => UniversalBle.disconnect(id);

  @override
  Stream<bool> connectionStream(String id) => UniversalBle.connectionStream(id);

  @override
  Future<void> discoverServices(String id) => UniversalBle.discoverServices(id);

  @override
  Future<int> requestMtu(String id, int mtu) => UniversalBle.requestMtu(id, mtu);

  @override
  Stream<Uint8List> notifications(String id) => UniversalBle.characteristicValueStream(id, kNusTx, serviceId: kNusService);

  @override
  Future<void> subscribe(String id) => UniversalBle.subscribeNotifications(id, kNusService, kNusTx);

  @override
  Future<void> write(String id, Uint8List data, {Duration? timeout}) => UniversalBle.write(id, kNusService, kNusRx, data, timeout: timeout);

  @override
  Future<String?> findKernel(String? only, Duration timeout, {bool fallback = false}) async {
    String? other;
    final d = await findDevice((x) {
      if (!isKernel(x)) return false;
      if (only == null || x.deviceId == only) return true;
      if (fallback) other ??= x.deviceId;
      return false;
    }, timeout: timeout);
    return d?.deviceId ?? other;
  }
}

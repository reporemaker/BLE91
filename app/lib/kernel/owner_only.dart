/// Dosyayı yalnız sahibinin okuyup yazabileceği hale getirir (posix izni 0600). Dart'ın dosya API'si izinle dosya
/// açamaz; bu yüzden C kitaplığının chmod'u doğrudan çağrılır (macOS ve Android'de aynı kod). Olmazsa `chmod 600`
/// komutu denenir. Windows'ta ve web'de bir şey yapmaz.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

typedef _ChmodApple = Int32 Function(Pointer<Uint8>, Uint16); // mode_t: macOS'ta 16 bit
typedef _ChmodPosix = Int32 Function(Pointer<Uint8>, Uint32); // Android/Linux'ta 32 bit
typedef _Chmod = int Function(Pointer<Uint8>, int);
typedef _MallocC = Pointer<Uint8> Function(IntPtr);
typedef _Malloc = Pointer<Uint8> Function(int);
typedef _FreeC = Void Function(Pointer<Uint8>);
typedef _Free = void Function(Pointer<Uint8>);

const int kOwnerOnly = 0x180; // 0600

bool get _posix => Platform.isMacOS || Platform.isIOS || Platform.isAndroid || Platform.isLinux;

/// İzni 0600 yapar; başarıda true. Hata atmaz.
bool restrictToOwner(String path) {
  if (!_posix) return false;
  if (_ffiChmod(path)) return true;
  try {
    return Process.runSync('chmod', ['600', path]).exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// Dosyanın izin bitleri (0777 maskeli); okunamazsa null.
int? permissionsOf(String path) {
  try {
    final st = FileStat.statSync(path);
    return st.type == FileSystemEntityType.notFound ? null : st.mode & 0x1FF;
  } catch (_) {
    return null;
  }
}

bool _ffiChmod(String path) {
  try {
    final lib = Platform.isAndroid ? DynamicLibrary.open('libc.so') : DynamicLibrary.process();
    final chmod = Platform.isMacOS || Platform.isIOS
        ? lib.lookupFunction<_ChmodApple, _Chmod>('chmod')
        : lib.lookupFunction<_ChmodPosix, _Chmod>('chmod');
    final malloc = lib.lookupFunction<_MallocC, _Malloc>('malloc');
    final free = lib.lookupFunction<_FreeC, _Free>('free');
    final name = utf8.encode(path);
    final p = malloc(name.length + 1);
    if (p.address == 0) return false;
    try {
      p.asTypedList(name.length + 1)
        ..setAll(0, name)
        ..[name.length] = 0;
      return chmod(p, kOwnerOnly) == 0;
    } finally {
      free(p);
    }
  } catch (_) {
    return false;
  }
}

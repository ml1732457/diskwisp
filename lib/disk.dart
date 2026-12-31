import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';

String get home =>
    Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME']!;
String get systemRoot => Platform.isWindows
    ? '${Platform.environment['SystemDrive'] ?? 'C:'}\\'
    : '/System/Volumes/Data';

typedef Info = ({
  int stamp,
  int volume,
  int id,
  int links,
  int bytes,
  bool directory,
  bool skip
});
typedef Space = ({int total, int free});

abstract class Disk {
  static Disk open() => Platform.isMacOS ? MacDisk() : WindowsDisk();
  final buffer = calloc<Uint8>(256);
  late final data = ByteData.sublistView(buffer.asTypedList(256));
  Info? read(String path);
  Space? space(String path);
  void close() => calloc.free(buffer);
}

class MacDisk extends Disk {
  final stat = DynamicLibrary.process().lookupFunction<
      Int32 Function(Pointer<Utf8>, Pointer<Uint8>),
      int Function(Pointer<Utf8>, Pointer<Uint8>)>('lstat64');
  @override
  Info? read(String path) {
    final name = path.toNativeUtf8();
    final result = stat(name, buffer);
    malloc.free(name);
    if (result != 0) return null;
    // Darwin stat64 的 st_blocks 以 512 字节为单位，稀疏文件只计已分配块。
    final mode = data.getUint16(4, Endian.host) & 0xf000;
    return (
      stamp: data.getInt64(64, Endian.host) * 1000000000 +
          data.getInt64(72, Endian.host),
      volume: data.getInt32(0, Endian.host),
      id: data.getUint64(8, Endian.host),
      links: data.getUint16(6, Endian.host),
      bytes: data.getInt64(104, Endian.host) * 512,
      directory: mode == 0x4000,
      skip: mode != 0x4000 && mode != 0x8000
    );
  }

  @override
  Space? space(String path) {
    final result = Process.runSync('/bin/df', ['-kP', path]);
    if (result.exitCode != 0) return null;
    final row =
        (result.stdout as String).trim().split('\n').last.split(RegExp(r'\s+'));
    return (total: int.parse(row[1]) * 1024, free: int.parse(row[3]) * 1024);
  }
}

typedef _Query = Int32 Function(IntPtr, Int32, Pointer<Uint8>, Uint32);

class WindowsDisk extends Disk {
  final lib = DynamicLibrary.open('kernel32.dll');
  late final openFile = lib.lookupFunction<
      IntPtr Function(
          Pointer<Utf16>, Uint32, Uint32, IntPtr, Uint32, Uint32, IntPtr),
      int Function(
          Pointer<Utf16>, int, int, int, int, int, int)>('CreateFileW');
  late final query =
      lib.lookupFunction<_Query, int Function(int, int, Pointer<Uint8>, int)>(
          'GetFileInformationByHandleEx');
  late final release = lib
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  late final capacity = lib.lookupFunction<
      Int32 Function(
          Pointer<Utf16>, Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>),
      int Function(Pointer<Utf16>, Pointer<Uint64>, Pointer<Uint64>,
          Pointer<Uint64>)>('GetDiskFreeSpaceExW');
  @override
  Space? space(String path) {
    final name = path.toNativeUtf16();
    final sizes = buffer.cast<Uint64>();
    final ok = capacity(name, sizes, sizes + 1, sizes + 2);
    malloc.free(name);
    return ok == 0 ? null : (total: sizes[1], free: sizes[0]);
  }

  @override
  Info? read(String path) {
    final name =
        (path.startsWith('\\\\') ? path : '\\\\?\\$path').toNativeUtf16();
    // 仅查元数据，打开重解析点本身，避免跟随目录联接。
    final handle = openFile(name, 0, 7, 0, 3, 0x02200000, 0);
    malloc.free(name);
    if (handle == -1) return null;
    try {
      if (query(handle, 9, buffer, 8) == 0) return null;
      final attrs = data.getUint32(0, Endian.host);
      final dir = attrs & 16 != 0;
      final skip = attrs & 0x400 != 0;
      if (query(handle, 1, buffer, 24) == 0) return null;
      final bytes = data.getInt64(0, Endian.host);
      final links = data.getUint32(16, Endian.host);
      if (query(handle, 0, buffer, 40) == 0) return null;
      final stamp = data.getInt64(24, Endian.host);
      if (query(handle, 18, buffer, 24) == 0) return null;
      return (
        stamp: stamp,
        volume: data.getUint64(0, Endian.host),
        id: data.getUint64(8, Endian.host),
        links: links,
        bytes: bytes,
        directory: dir,
        skip: skip
      );
    } finally {
      release(handle);
    }
  }
}

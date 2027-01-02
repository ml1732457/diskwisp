import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'protection.dart';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'disk.dart';
import 'guard.dart';
export 'guard.dart';
import 'rules.dart';
import 'scan.dart';

// 使用系统排他移动，防止应用重建同名文件后被恢复操作覆盖。
void moveExclusive(String from, String to) {
  if (Platform.isMacOS) {
    final move = DynamicLibrary.process().lookupFunction<
        Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Uint32),
        int Function(Pointer<Utf8>, Pointer<Utf8>, int)>('renamex_np');
    final a = from.toNativeUtf8(), b = to.toNativeUtf8();
    try {
      if (move(a, b, 4) == 0) return;
    } finally {
      malloc.free(a);
      malloc.free(b);
    }
  } else if (Platform.isWindows) {
    final move = DynamicLibrary.open('kernel32.dll').lookupFunction<
        Int32 Function(Pointer<Utf16>, Pointer<Utf16>),
        int Function(Pointer<Utf16>, Pointer<Utf16>)>('MoveFileW');
    final a = from.toNativeUtf16(), b = to.toNativeUtf16();
    try {
      if (move(a, b) != 0) return;
    } finally {
      malloc.free(a);
      malloc.free(b);
    }
  }
  throw '移动失败，请检查同名文件、占用、权限及磁盘位置。';
}

String explain(Object error) {
  if (error is FileSystemException) {
    final code = error.osError?.errorCode;
    if (code == 2 || code == 3) return '路径已变化，请重新扫描。';
    if (code == 32 || code == 33) return '文件正在使用，请退出相关应用。';
    if (code == 1 || code == 13 || code == 5) return '权限不足，请检查目录访问权限。';
  }
  return error.toString();
}

class Receipt {
  final String box, path, state;
  final int bytes;
  Receipt(this.box, this.path, this.state, this.bytes);
  String get payload => p.join(box, 'payload');
  bool get recoverable =>
      state == '已隔离' ||
      state == '待核实' &&
          FileSystemEntity.typeSync(payload, followLinks: false) !=
              FileSystemEntityType.notFound;
  String get date => DateTime.fromMillisecondsSinceEpoch(
          int.parse(p.basename(box).split('-')[1]))
      .toString()
      .substring(0, 16);
}

List<Receipt> records() {
  final result = <Receipt>[];
  final root = Directory(vault);
  if (!root.existsSync()) return result;
  final disk = Disk.open();
  try {
    checkParents(disk, p.join(vault, 'item'));
    for (final dir
        in root.listSync(followLinks: false).whereType<Directory>()) {
      if (!RegExp(r'^QZ-\d{13}-[a-zA-Z0-9]+$').hasMatch(p.basename(dir.path))) {
        continue;
      }
      try {
        final data =
            jsonDecode(File(p.join(dir.path, 'item.json')).readAsStringSync());
        final marker = File(p.join(dir.path, 'status'));
        result.add(Receipt(
            dir.path,
            data['path'],
            File(p.join(dir.path, 'restored')).existsSync()
                ? '已恢复'
                : marker.existsSync()
                    ? marker.readAsStringSync()
                    : '待核实',
            data['bytes']));
      } catch (_) {
        result.add(Receipt(dir.path, dir.path, '记录不完整，请手动检查隔离区', 0));
      }
    }
  } finally {
    disk.close();
  }
  return result..sort((a, b) => b.box.compareTo(a.box));
}

Future<void> clean(Item e, bool permanent) => Isolate.run(() {
      final disk = Disk.open();
      try {
        final path = Platform.isMacOS ? canonical(e.path) : e.path;
        Directory(vault).createSync();
        checkParents(disk, p.join(vault, 'item'));
        final dir = Directory(vault)
            .createTempSync('QZ-${DateTime.now().millisecondsSinceEpoch}-');
        final marker = File(p.join(dir.path, 'status'));
        // 动作前落盘，异常退出时仍可通过原路径和文件标识定位隔离内容。
        File(p.join(dir.path, 'item.json')).writeAsStringSync(
            jsonEncode({
              'path': path,
              'bytes': e.bytes,
              'volume': e.identity?.volume,
              'id': e.identity?.id,
              'permanent': permanent
            }),
            flush: true);
        try {
          inspect(e, permanent: permanent);
          if (!permanent) {
            if (disk.read(path) != e.identity) throw '项目已变化，请重新扫描。';
            moveExclusive(path, p.join(dir.path, 'payload'));
          }
        } catch (error) {
          marker.writeAsStringSync('未完成 · ${explain(error)}', flush: true);
          rethrow;
        }
        marker.writeAsStringSync(permanent ? '已永久删除' : '已隔离', flush: true);
      } finally {
        disk.close();
      }
    });

void archiveCopy(String path, Info info) {
  final disk = Disk.open();
  try {
    Directory(vault).createSync();
    checkParents(disk, p.join(vault, 'item'));
    final dir = Directory(vault)
        .createTempSync('QZ-${DateTime.now().millisecondsSinceEpoch}-');
    File(p.join(dir.path, 'item.json')).writeAsStringSync(
        jsonEncode({
          'path': path,
          'bytes': info.bytes,
          'volume': info.volume,
          'id': info.id,
          'permanent': false,
          'duplicate': true
        }),
        flush: true);
    checkParents(disk, path);
    if (disk.read(path) != info) throw '副本已变化';
    moveExclusive(path, p.join(dir.path, 'payload'));
    File(p.join(dir.path, 'status')).writeAsStringSync('已隔离', flush: true);
  } finally {
    disk.close();
  }
}

Future<void> restore(Receipt entry) => Isolate.run(() {
      Protection.load();
      final disk = Disk.open();
      try {
        if (!entry.recoverable ||
            p.dirname(entry.box) != vault ||
            Protection.blocks(entry.path) ||
            !p.isAbsolute(entry.path) ||
            p.normalize(entry.path) != entry.path) {
          throw '无法核实原路径。';
        }
        checkParents(disk, entry.payload);
        checkParents(disk, entry.path);
        final data =
            jsonDecode(File(p.join(entry.box, 'item.json')).readAsStringSync());
        final meta = disk.read(entry.payload);
        if ((!allowedPath(entry.path) &&
                (data['duplicate'] != true ||
                    meta == null ||
                    meta.directory ||
                    meta.links != 1 ||
                    overlaps(entry.path, vault))) ||
            data['permanent'] != false ||
            data['path'] != entry.path ||
            meta == null ||
            meta.skip ||
            meta.volume != data['volume'] ||
            meta.id != data['id']) {
          throw '隔离内容已变化，请手动检查。';
        }
        if (FileSystemEntity.typeSync(entry.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          throw '原位置已有同名项目，已保留两个版本。';
        }
        moveExclusive(entry.payload, entry.path);
        File(p.join(entry.box, 'restored')).createSync(exclusive: true);
      } finally {
        disk.close();
      }
    });

Future<void> runBatch(List<Item> items, bool Function() stopped,
    Future<void> Function(Item) run) async {
  for (final item in items) {
    if (stopped()) break;
    await run(item);
  }
}

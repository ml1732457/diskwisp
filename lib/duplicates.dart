import 'dart:io';
import 'dart:isolate';
import 'package:path/path.dart' as p;
import 'cleanup.dart';
import 'disk.dart';

import 'protection.dart';
import 'rules.dart';

typedef CopyInfo = ({String path, Info info, int length});
bool privateArea(String path) {
  final key = normalized(path);
  return overlaps(path, vault) && key.startsWith(normalized(vault)) ||
      key == normalized(protectionFile.path) ||
      [
        p.join(home, 'Library'),
        p.join(home, 'AppData'),
        '/System',
        '/Applications',
        '/Library',
        '/private/etc',
        '/private/var/db',
        '/usr',
        '/bin',
        '/sbin',
        if (Platform.isWindows) ...[
          p.join(systemRoot, 'Windows'),
          p.join(systemRoot, 'Program Files'),
          p.join(systemRoot, 'ProgramData')
        ]
      ].any((r) =>
          key == normalized(r) || p.posix.isWithin(normalized(r), key)) ||
      p.split(path).any((name) =>
          name.startsWith('.') ||
          RegExp(r'\.(app|bundle|framework|photoslibrary|photolibrary|pkg|pages|numbers|key|rtfd|xcodeproj)$',
                  caseSensitive: false)
              .hasMatch(name)) ||
      sensitive(path);
}

// 分块逐字节核对，避免把同大小或仅部分相同的文件当成副本。
bool identicalBytes(CopyInfo a, CopyInfo b) {
  if (a.length != b.length || a.length <= 0) return false;
  final x = File(a.path).openSync();
  try {
    final y = File(b.path).openSync();
    try {
      for (var left = a.length; left > 0; left -= 65536) {
        final n = left > 65536 ? 65536 : left;
        final u = x.readSync(n), v = y.readSync(n);
        if (u.length != n || v.length != n) return false;
        for (var i = 0; i < n; i++) {
          if (u[i] != v[i]) return false;
        }
      }
      return x.readByteSync() == -1 && y.readByteSync() == -1;
    } finally {
      y.closeSync();
    }
  } finally {
    x.closeSync();
  }
}

class Copies {
  final groups = <List<CopyInfo>>[];
  int skipped = 0, files = 0;
  bool truncated = false;
}

Copies findCopies(String folder) {
  Protection.load();
  if (Protection.invalid) throw '保护名单读取失败，已停止扫描';
  final root = Directory(folder).resolveSymbolicLinksSync();
  final result = Copies();
  final disk = Disk.open();
  try {
    final device = disk.read(root);
    if (Protection.paths.any((e) =>
            normalized(root) == normalized(e) ||
            p.posix.isWithin(normalized(e), normalized(root))) ||
        device == null ||
        device.skip ||
        privateArea(root) ||
        normalized(root) == normalized(home) ||
        p.dirname(root) == root) {
      throw '请选取具体的个人文件夹，例如下载目录';
    }
    final stack = [root];
    final sizes = <int, List<CopyInfo>>{};
    int entries = 0;
    while (stack.isNotEmpty && !result.truncated) {
      final dir = stack.removeLast();
      if (disk.read(dir)?.skip != false) {
        result.skipped++;
        continue;
      }
      try {
        for (final entry in Directory(dir).listSync(followLinks: false)) {
          if (++entries > 50000) {
            result.truncated = true;
            break;
          }
          final path = entry.path;
          try {
            final info = disk.read(path);
            if (info == null ||
                info.skip ||
                info.volume != device.volume ||
                privateArea(path) ||
                Protection.paths.any((e) =>
                    normalized(path) == normalized(e) ||
                    p.posix.isWithin(normalized(e), normalized(path)))) {
              result.skipped++;
              continue;
            }
            if (info.directory) {
              stack.add(path);
              continue;
            }
            if (info.links != 1 || info.bytes <= 0) {
              result.skipped++;
              continue;
            }
            final length = File(path).lengthSync();
            if (length <= 0) continue;
            result.files++;
            sizes
                .putIfAbsent(length, () => [])
                .add((path: path, info: info, length: length));
          } on FileSystemException {
            result.skipped++;
          }
        }
      } on FileSystemException {
        result.skipped++;
      }
    }
    for (final items in sizes.values.where((v) => v.length > 1)) {
      final buckets = <List<CopyInfo>>[];
      for (final item in items) {
        try {
          List<CopyInfo>? match;
          for (final group in buckets) {
            if (group.first.info.id != item.info.id &&
                identicalBytes(group.first, item)) {
              match = group;
              break;
            }
          }
          if (match == null) {
            buckets.add([item]);
          } else {
            match.add(item);
          }
        } on FileSystemException {
          result.skipped++;
        }
      }
      result.groups.addAll(buckets.where((g) => g.length > 1));
    }
    result.groups.sort((a, b) => b.first.length.compareTo(a.first.length));
    return result;
  } finally {
    disk.close();
  }
}

Future<void> isolateCopy(CopyInfo keep, CopyInfo copy) => Isolate.run(() {
      final disk = Disk.open();
      try {
        void verify() {
          Protection.load();
          if (keep.info.id == copy.info.id ||
              keep.info.volume != copy.info.volume) {
            throw '必须保留独立副本';
          }
          for (final e in [keep, copy]) {
            checkParents(disk, e.path);
            if (Protection.blocks(e.path) ||
                privateArea(e.path) ||
                e.info.links != 1 ||
                e.info.directory ||
                e.info.skip ||
                disk.read(e.path) != e.info) {
              throw '文件已变化或受保护，请重新扫描';
            }
          }
        }

        verify();
        if (!identicalBytes(keep, copy)) throw '内容不同，已停止';
        verify();
        archiveCopy(copy.path, copy.info);
      } finally {
        disk.close();
      }
    });

import 'dart:io';
import 'protection.dart';
import 'package:path/path.dart' as p;
import 'disk.dart';
import 'rules.dart';
import 'scan.dart';

const destination = '隔离区';
String get vault => p.join(home, 'Qingzhou Recovery');
bool allowedPath(String path) {
  final target = Platform.isMacOS ? canonical(path) : path;
  if (p.normalize(target) != target || sensitive(target)) return false;
  if (buildCache(target) != null) return true;
  return quickFolders.any((root) => p.isWithin(root, target));
}

bool bulkEligible(Item e) =>
    restriction(e) == null &&
    e.rule.risk != Risk.fetch &&
    !(e.rule.group == Group.dev && e.rule.risk == Risk.review);
String? restriction(Item e) {
  if (Protection.blocks(e.path)) return '已加入保护名单，或目录包含受保护内容。';
  if (!allowedPath(e.path) ||
      !(e.rule.group == Group.cache && e.rule.risk == Risk.review ||
          e.rule == buildCache(e.path))) {
    return '受保护 · 未匹配独立清理规则。';
  }
  if (e.retained) return '已保留最新两个 Gradle 稳定版本。';
  if (e.blocked || e.identity == null) return '含链接、敏感资料或未读取内容，请深入检查。';
  if (e.bytes == 0) return '无可释放空间。';
  return null;
}

void checkTool(String path) {
  if (buildCache(path) == null) return;
  final toolName = buildCache(path)!.title;
  if (['pip', 'Yarn', 'Cargo', 'Playwright', 'Puppeteer'].contains(toolName)) {
    return;
  }
  final result = Platform.isMacOS
      ? Process.runSync('/bin/ps', ['-axo', 'comm='])
      : Process.runSync('tasklist.exe', ['/FO', 'CSV', '/NH']);
  if (result.exitCode != 0) throw '无法核实工具状态，请关闭相关工具后重试。';
  final tool = path.contains('Xcode')
      ? 'Xcode'
      : path.contains('.gradle')
          ? 'Gradle'
          : 'npm';
  final pattern = switch (tool) {
    'Xcode' => r'Xcode|xcodebuild|XCBBuildService|swift-frontend',
    'Gradle' => r'java|gradle|studio64',
    _ => r'npm|node'
  };
  final names = (result.stdout as String).split('\n').map((line) =>
      Platform.isWindows
          ? line.split(',').first.replaceAll('"', '')
          : p.basename(line.trim()));
  if (names
      .any(RegExp('^($pattern)(?:[.]exe)?\$', caseSensitive: false).hasMatch)) {
    throw '检测到 $tool 或相关进程，请退出后重试。';
  }
}

void checkParents(Disk disk, String path) {
  while (p.dirname(path) != path) {
    path = p.dirname(path);
    final info = disk.read(path);
    if (info == null || info.skip || !info.directory) throw '上级路径不可访问或为链接。';
  }
}

void inspect(Item e, {bool permanent = false}) {
  Protection.load();
  final reason = restriction(e);
  if (reason != null) throw reason;
  if (protectedWrapper(e.path)) throw '版本列表已变化，保留最新版本。';
  checkTool(e.path);
  final disk = Disk.open();
  try {
    final target = Platform.isMacOS ? canonical(e.path) : e.path;
    if (p.normalize(target) != target) throw '路径异常。';
    checkParents(disk, target);
    if (disk.read(target) != e.identity) throw '项目已变化，请重新扫描。';
    final plan = <(String, Info)>[];
    final next = Item(e.path, e.rule, folder: e.folder);
    final stack = [e.path];
    while (stack.isNotEmpty) {
      final path = stack.removeLast();
      final meta = disk.read(path);
      if (meta == null ||
          meta.skip ||
          meta.volume != e.identity!.volume ||
          sensitive(path)) {
        throw '存在无法核实或受保护的文件，已停止清理。';
      }
      if (permanent) {
        plan.add((Platform.isMacOS ? canonical(path) : path, meta));
      }
      next.observe(path, meta);
      if (meta.directory) {
        for (final child in Directory(path).listSync(followLinks: false)) {
          stack.add(child.path);
        }
      } else {
        next.count(meta.bytes);
      }
    }
    if (next.blocked ||
        e.entries != next.entries ||
        e.signature != next.signature ||
        next.files != e.files ||
        next.bytes != e.bytes ||
        disk.read(target) != e.identity) {
      throw '目录内容已变化或包含链接，请重新扫描。';
    }
    // 先完整核对扫描快照，再从叶节点开始移除。目录只允许在空时删除。
    for (final (path, expected) in plan.reversed) {
      checkParents(disk, path);
      final actual = disk.read(path);
      if (actual == null ||
          actual.skip ||
          actual.volume != expected.volume ||
          actual.id != expected.id ||
          actual.directory != expected.directory ||
          (!expected.directory && actual != expected)) {
        throw '清理过程中路径或文件已改变，已停止处理此项。';
      }
      if (expected.directory) {
        Directory(path).deleteSync(recursive: false);
      } else {
        File(path).deleteSync();
      }
    }
  } finally {
    disk.close();
  }
}

import 'package:diskwisp/duplicates.dart';
import 'package:diskwisp/protection.dart';
import 'dart:io';
import 'dart:isolate';
import 'package:path/path.dart' as p;
import 'package:diskwisp/cleanup.dart';
import 'package:diskwisp/disk.dart';
import 'package:diskwisp/rules.dart';
import 'package:diskwisp/scan.dart';

void check(bool value, String why) {
  if (!value) throw StateError(why);
}

Future<void> blocked(Future<void> action) async {
  try {
    await action;
  } catch (_) {
    return;
  }
  throw StateError('应拦截此操作');
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    final root = Directory.systemTemp.createTempSync('qz-fixture-');
    try {
      final dir = root.resolveSymbolicLinksSync();
      final result = await Process.run(Platform.resolvedExecutable, [
        '--packages=.dart_tool/package_config.json',
        'script/fixture.dart',
        dir
      ], environment: {
        'HOME': dir,
        'USERPROFILE': dir
      });
      stdout.write(result.stdout);
      stderr.write(result.stderr);
      exitCode = result.exitCode;
    } finally {
      root.deleteSync(recursive: true);
    }
    return;
  }
  check(
      home == args.single &&
          p.basename(home).startsWith('qz-fixture-') &&
          Directory(home).listSync().isEmpty,
      '仅允许使用临时目录');
  final root = quickFolders.first;
  File sample(String name) {
    final f = File(p.joinAll([root, ...name.split('/')]));
    f.createSync(recursive: true);
    f.writeAsBytesSync(List.filled(8192, 65));
    return f;
  }

  final original = sample('pass/a');
  final changed = sample('change/item');
  final nested = sample('delete/sub/file');
  sample('secret/secret.pem');
  if (Platform.isMacOS) Link(p.join(root, 'alias')).createSync(original.path);
  final port = ReceivePort();
  await Isolate.spawn(scan, (quickRoot, port.sendPort));
  final report = await port.firstWhere(
      (v) => v is Report && (v.done || v.failure.isNotEmpty)) as Report;
  port.close();
  check(
      report.failure.isEmpty &&
          report.bytes ==
              report.groups.values.fold<int>(0, (n, e) => n + e.bytes),
      '汇总');
  Item item(String key) => report.groups[p.join(root, key)]!;
  check(restriction(item('secret')) != null, '嵌套凭据');
  if (Platform.isMacOS) check(report.skips > 0, '跳过链接');
  changed.writeAsBytesSync(List.filled(65536, 66));
  await blocked(clean(item('change'), true));
  check(changed.lengthSync() == 65536, '保留已修改项');
  await clean(item('pass'), false);
  check(!original.existsSync(), '移入隔离区');
  final receipt = records().singleWhere((e) => e.recoverable);
  sample('pass/b');
  await blocked(restore(receipt));
  File(p.join(root, 'pass', 'b')).deleteSync();
  original.parent.deleteSync();
  await restore(receipt);
  check(original.lengthSync() == 8192, '恢复原文件');
  await clean(item('delete'), true);
  check(
      !nested.existsSync() &&
          records().any((e) => e.state == '已永久删除') &&
          records().any((e) => e.state == '已恢复'),
      '永久删除与记录');
  final folder = Directory(p.join(home, 'Downloads'))..createSync();
  final a = File(p.join(folder.path, 'A'))
    ..writeAsBytesSync(List.filled(8192, 42));
  final b = File(p.join(folder.path, 'B'))
    ..writeAsBytesSync(List.filled(8192, 42));
  File(p.join(folder.path, 'C')).writeAsBytesSync(List.filled(8192, 43));
  final group = findCopies(folder.path).groups.single;
  check(group.length == 2, '同大小但内容不同');
  final keeper = group.singleWhere((e) => e.path == a.path);
  final duplicate = group.singleWhere((e) => e.path == b.path);
  Protection.save([folder.path]);
  await blocked(isolateCopy(keeper, duplicate));
  Protection.save([]);
  await isolateCopy(keeper, duplicate);
  check(!b.existsSync() && a.existsSync(), '保留一份');
  await restore(records().singleWhere((e) => e.recoverable));
  check(b.existsSync(), '副本恢复');
  final fresh = findCopies(folder.path).groups.single;
  a.writeAsStringSync('changed');
  await blocked(isolateCopy(fresh.singleWhere((e) => e.path == a.path),
      fresh.singleWhere((e) => e.path == b.path)));
  check(b.existsSync(), '保留项发生变化');
  stdout.writeln('PASS · 副本隔离、保护、恢复和保留项变化');
  stdout.writeln('PASS · 隔离、同名保护、恢复、永久删除、变更拦截、记录、统计');
}

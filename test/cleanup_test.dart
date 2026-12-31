import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:diskwisp/cleanup.dart';
import 'package:diskwisp/rules.dart';

void main() {
  test('缓存根目录与相似前缀目录不可清理', () {
    final root = quickFolders.first;
    expect(allowedPath(root), isFalse);
    expect(allowedPath(p.join('${root}_backup', 'cache')), isFalse);
    expect(allowedPath(p.join(root, 'item')), isTrue);
  });

  test('排他移动保留同名文件和原始内容', () {
    final dir = Directory.systemTemp.createTempSync('diskwisp-test-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final src = File(p.join(dir.path, '隔离项'))..writeAsStringSync('original');
    final dst = File(p.join(dir.path, '同名文件'))..writeAsStringSync('new');
    expect(() => moveExclusive(src.path, dst.path), throwsA(isA<String>()));
    expect(src.readAsStringSync(), 'original');
    expect(dst.readAsStringSync(), 'new');
  });

  test('中断的隔离只有在内容仍存在时才可恢复', () {
    final dir = Directory.systemTemp.createTempSync('diskwisp-test-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final pending = Receipt(dir.path, 'example', '待核实', 1);
    expect(pending.recoverable, isFalse);
    File(pending.payload).writeAsStringSync('a');
    expect(pending.recoverable, isTrue);
    expect(Receipt(dir.path, 'example', '已永久删除', 1).recoverable, isFalse);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:diskwisp/protection.dart';
import 'package:diskwisp/rules.dart';
import 'package:diskwisp/guard.dart';
import 'package:diskwisp/scan.dart';
import 'package:diskwisp/disk.dart';
import 'package:path/path.dart' as p;

void main() {
  test('保护上下级且不干扰同名前缀', () {
    final root = p.join(home, 'example');
    expect(overlaps(root, p.join(root, 'x')), isTrue);
    expect(overlaps(p.join(root, 'x'), root), isTrue);
    expect(overlaps(root, '${root}2'), isFalse);
  });
  test('开发缓存不参加全选，模型保持保护', () {
    final path = p.join(home, '.cargo', 'registry', 'cache');
    final item = Item(path, buildCache(path)!)
      ..bytes = 10
      ..identity = (
        volume: 1,
        id: 1,
        stamp: 1,
        links: 1,
        bytes: 10,
        directory: true,
        skip: false
      );
    expect(restriction(item), isNull);
    expect(bulkEligible(item), isFalse);
    expect(allowedPath(p.join(home, '.ollama', 'models')), isFalse);
  });
}

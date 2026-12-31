import 'package:diskwisp/cleanup.dart' show runBatch;
import 'package:diskwisp/scan.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:diskwisp/media.dart';
import 'package:diskwisp/main.dart' as app;
import 'package:diskwisp/rules.dart';
import 'package:diskwisp/guard.dart';
import 'package:diskwisp/disk.dart';

void main() {
  test('版本按数字排序并合并 bin 和 all', () {
    expect(
        latestWrappers([
          'gradle-8.9-bin',
          'gradle-8.10-all',
          'gradle-8.10-bin',
          'gradle-7.1-bin',
          'gradle-9.0-rc1-bin'
        ]),
        {'8.10', '8.9'});
  });
  test('批量停止保留后续项目', () async {
    final seen = <String>[];
    await runBatch(
        [Item('a', unknown), Item('b', unknown)], () => seen.isNotEmpty,
        (e) async {
      seen.add(e.path);
    });
    expect(seen, ['a']);
  });

  test('保护归档、源码和凭据', () {
    for (final path in [
      'Library/Developer/Xcode/Archives',
      'Library/Developer/Xcode/DerivedData/project/SourcePackages',
      '.gradle/gradle.properties',
      'Downloads/demo.zip',
      'Library/Caches/project/.env.local'
    ]) {
      expect(allowedPath(p.joinAll([home, ...path.split('/')])), isFalse);
    }
  });
  test('识别具体可重建目录', () {
    expect(
        buildCache(p.join(home, '.gradle', 'caches', '8.1', 'kotlin-dsl'))
            ?.risk,
        Risk.build);
    expect(buildCache(p.join(home, '.gradle', 'caches', '8.1', 'modules-2')),
        isNull);
  });
  test('大视频边界和图库保护', () {
    expect(bigVideo('a.MOV', 100000000), isTrue);
    expect(bigVideo('a.mp4', 99999999), isFalse);
    expect(bigVideo('a.zip', 100000000), isFalse);
    expect(protectedMedia(p.join('Photos.photoslibrary', 'originals', 'a.jpg')),
        isTrue);
  });
  test('相似度与色差', () {
    expect(Fingerprint(0, [0, 1, 2]).near(Fingerprint(1, [2, 2, 3])), isTrue);
    expect(Fingerprint(0, [0, 1, 2]).near(Fingerprint(0, [200, 200, 200])),
        isFalse);
    expect(Fingerprint(0, [1]).near(Fingerprint(255, [1])), isFalse);
  });
  test('照片缩略图解码', () async {
    final bytes = File('assets/diskwisp.png').readAsBytesSync();
    final a = await fingerprint(bytes);
    expect(a.near(await fingerprint(bytes)), isTrue);
  });
  testWidgets('最小窗口与首页入口', (tester) async {
    tester.view.physicalSize = const Size(850, 610);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    app.main();
    await tester.pump();
    expect(find.text('照片与视频'), findsOneWidget);
    expect(find.text('清理记录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

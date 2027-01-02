import 'package:path/path.dart' as p;
import 'dart:io';
import 'dart:isolate';
import 'disk.dart';
import 'rules.dart';

class Item {
  final String path;
  final Rule rule;
  final bool folder;
  int bytes = 0, files = 0;
  Info? identity;
  int entries = 0, signature = 0;
  bool blocked = false;
  bool retained = false;
  void observe(String name, Info info) {
    if (rule.group != Group.cache && rule.group != Group.dev) return;
    if (sensitive(name)) blocked = true;
    if (path == name) identity = info;
    entries++;
    signature +=
        (name.hashCode * 1000003 ^ info.id * 1000033 ^ info.stamp ^ info.bytes);
    if (!info.directory && info.links != 1) blocked = true;
  }

  Item(this.path, this.rule, {this.folder = true});
  void count(int size) {
    bytes += size;
    files++;
  }
}

class Report {
  final String root;
  Space? space;
  int directories = 0, elapsedMs = 0;
  int files = 0, bytes = 0, errors = 0, skips = 0, duplicates = 0;
  String current = '', failure = '';
  bool done = false;
  final issues = List.generate(3, (_) => <(String, String)>[]);
  void issue(int kind, String path, String reason) {
    if (kind == 0) {
      errors++;
    } else if (kind == 1) {
      skips++;
    } else {
      duplicates++;
    }
    if (issues[kind].length < 500) issues[kind].add((path, reason));
  }

  final groups = <String, Item>{};
  final children = <String, Item>{};
  final large = <Item>[];
  Report(this.root);
  void error(String path, [FileSystemException? error]) {
    final code = error?.osError?.errorCode;
    final denied = Platform.isWindows ? code == 5 : code == 1 || code == 13;
    issue(
        0,
        path,
        denied
            ? '权限受限'
            : code == 2
                ? '已不存在'
                : '读取失败');
  }

  void record(String path, Info meta, Item child, Item bucket) {
    final size = meta.bytes;
    files++;
    bytes += size;
    child.count(size);
    bucket.count(size);
    if (size >= 100000000 && (large.length < 100 || size > large.last.bytes)) {
      large.add(Item(path, bucket.rule, folder: false)
        ..observe(path, meta)
        ..count(size));
      large.sort((a, b) => b.bytes.compareTo(a.bytes));
      if (large.length > 100) large.removeLast();
    }
  }
}

void scan((String, SendPort) request) async {
  final (root, port) = request;
  final r = Report(root);
  final disk = Disk.open();
  final control = ReceivePort();
  var stop = false;
  control.listen((_) {
    stop = true;
  });
  port.send(control.sendPort);
  final elapsed = Stopwatch()..start();
  final timer = Stopwatch()..start();
  try {
    final fast = root == quickRoot;
    final start = disk.read(fast ? home : root);
    if (start == null || start.skip || !start.directory) {
      throw Exception('无法访问此目录，或它是一个链接。');
    }
    r.space = disk.space(fast ? home : root);
    final rules = makeRules();
    Rule initial = unknown;
    var best = 0;
    final key = canonical(root);
    for (final e in rules.entries) {
      if ((key == e.key || key.startsWith('${e.key}/')) &&
          e.key.length > best) {
        initial = e.value;
        best = e.key.length;
      }
    }
    final seen = <int>{};
    final stack = <(String, Item?, Item)>[(root, null, Item(root, initial))];
    if (fast) {
      stack.clear();
      for (final path in quickFolders.reversed) {
        final meta = disk.read(path);
        if (meta == null) {
          if (Directory(path).existsSync()) r.error(path);
          continue;
        }
        if (meta.skip || !meta.directory || meta.volume != start.volume) {
          r.issue(1, path, '非普通目录');
          continue;
        }
        stack.add((path, null, Item(path, rules[canonical(path)]!)));
      }
      final original = stack.toList();
      stack.clear();
      void include(String path, String title, Group group) {
        if (!p.isWithin(home, path) || r.groups.containsKey(path)) return;
        var current = home;
        for (final part in p.split(p.relative(path, from: home))) {
          current = p.join(current, part);
          final meta = disk.read(current);
          if (meta == null) return;
          if (meta.skip || meta.volume != start.volume || !meta.directory) {
            r.issue(1, current, '非普通目录');
            return;
          }
        }
        final rule = buildCache(path) ??
            rules[canonical(path)] ??
            (
              group: group,
              title: title,
              risk: Risk.review,
              note: '扩展扫描只统计占用。可能包含离线资料、调试文件或项目依赖。'
            );
        final bucket = Item(path, rule);
        r.groups[path] = bucket;
        final info = disk.read(path);
        if (info == null) {
          r.groups.remove(path);
          r.error(path);
          return;
        }
        bucket.observe(path, info);
        final child = Item(path, rule)..observe(path, info);
        r.children[path] = child;
        stack.add((path, child, bucket));
      }

      void discover(String parent, void Function(String) visit) {
        final base = p.joinAll([home, ...parent.split('/')]);
        if (!Directory(base).existsSync()) return;
        try {
          for (final entry in Directory(base).listSync(followLinks: false)) {
            if (entry is Directory) visit(entry.path);
          }
        } on FileSystemException catch (e) {
          r.error(base, e);
        }
      }

      for (final entry in {
        for (final pair in moreCaches.entries)
          if (!pair.key.startsWith('Library/Caches/')) pair.key: pair.value,
        '.gradle/daemon': 'Gradle 后台服务',
        '.gradle/caches': 'Gradle 依赖缓存',
        '.gradle/wrapper/dists': 'Gradle 发行包',
        if (Platform.isMacOS)
          'Library/Developer/Xcode/DerivedData': 'Xcode 编译缓存',
        if (Platform.isMacOS)
          'Library/Developer/Xcode/iOS DeviceSupport': 'Xcode 设备符号',
        if (Platform.isMacOS) '.npm/_cacache': 'npm 缓存',
        if (Platform.isWindows) 'AppData/Local/npm-cache/_cacache': 'npm 缓存',
      }.entries) {
        include(
            p.joinAll([home, ...entry.key.split('/')]), entry.value, Group.dev);
      }
      if (Platform.isMacOS) {
        discover(
            'Library/Containers',
            (dir) => include(p.join(dir, 'Data', 'Library', 'Caches'),
                p.basename(dir), Group.data));
        void appCache(String dir, String label) {
          for (final leaf in ['Cache', 'Code Cache', 'GPUCache']) {
            include(p.join(dir, leaf), '$label · $leaf', Group.data);
          }
        }

        discover('Library/Application Support',
            (dir) => appCache(dir, p.basename(dir)));
        for (final name in [
          'Google/Chrome',
          'Microsoft Edge',
          'BraveSoftware/Brave-Browser'
        ]) {
          discover('Library/Application Support/$name', (profile) {
            if (p.basename(profile) == 'Default' ||
                p.basename(profile).startsWith('Profile ')) {
              appCache(
                  profile, '${name.split("/").last} · ${p.basename(profile)}');
            }
          });
        }
      }
      stack.addAll(original);

      if (stack.isEmpty) r.failure = '没有找到可访问的缓存目录';
    }
    // 按实际路径继承规则，遇到更具体的目录才覆盖。一个文件只归入一个分组。
    while (stack.isNotEmpty && !stop) {
      final (dir, top, base) = stack.removeLast();
      r.current = dir;
      r.directories++;
      try {
        await for (final entry in Directory(dir).list(followLinks: false)) {
          if (timer.elapsedMilliseconds > 350) {
            r.elapsedMs = elapsed.elapsedMilliseconds;
            port.send(r);
            await Future<void>.delayed(Duration.zero);
            timer.reset();
            if (stop) break;
          }
          final path = entry.path;
          if (entry is Link) {
            top?.blocked = true;
            base.blocked = true;
            r.issue(1, path, '符号链接');
            continue;
          }
          final meta = disk.read(path);
          if (meta == null) {
            top?.blocked = true;
            base.blocked = true;
            r.error(path);
            continue;
          }
          if (meta.skip || meta.volume != start.volume) {
            top?.blocked = true;
            base.blocked = true;
            r.issue(1, path, meta.volume != start.volume ? '其他磁盘' : '特殊文件');
            continue;
          }
          // 对应用安装目录、容器和应用支持目录按直接子目录展示，避免把整个 Library 算给一个软件。
          final split = meta.directory &&
              base.path == dir &&
              const ['已安装软件', '应用配置与数据', '缓存与诊断记录'].contains(base.rule.title);
          final devRule =
              base.rule.group == Group.dev ? buildCache(path) : null;
          final rule = devRule ??
              (meta.directory &&
                      !(fast && top != null && base.rule.group != Group.cache)
                  ? rules[canonical(path)] ??
                      (split
                          ? (
                              group: base.rule.group,
                              title: path.split(Platform.pathSeparator).last,
                              risk: base.rule.risk,
                              note: base.rule.note
                            )
                          : null)
                  : null);
          final child = top ??
              (r.children[path] =
                  Item(path, rule ?? base.rule, folder: meta.directory));
          final bucket = rule != null || top == null
              ? r.groups.putIfAbsent(path,
                  () => Item(path, rule ?? base.rule, folder: meta.directory))
              : base;
          if (devRule != null && protectedWrapper(path)) {
            bucket.retained = true;
            if (child.path == path) child.retained = true;
          }
          child.observe(path, meta);
          bucket.observe(path, meta);
          if (meta.directory) {
            stack.add((path, child, bucket));
          } else {
            if (meta.links > 1 && !seen.add(meta.id)) {
              r.issue(2, path, '重复硬链接');
              continue;
            }
            r.record(path, meta, child, bucket);
          }
        }
      } on FileSystemException catch (e) {
        top?.blocked = true;
        base.blocked = true;
        r.error(e.path ?? dir, e);
      }
    }
  } catch (e) {
    r.failure = e.toString();
  } finally {
    disk.close();
    control.close();
    r.elapsedMs = elapsed.elapsedMilliseconds;
    r.done = !stop;
    port.send(r);
  }
}

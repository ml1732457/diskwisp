import 'settings.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'overview.dart';
import 'usage.dart';

bool protectedMedia(String path) => p.split(path.toLowerCase()).any((part) =>
    part.endsWith('.photoslibrary') ||
    part.endsWith('.photolibrary') ||
    part.endsWith('.app') ||
    part == 'qingzhou recovery');
bool bigVideo(String path, int bytes) =>
    bytes >= 100000000 &&
    const {
      '.mp4',
      '.mov',
      '.m4v',
      '.avi',
      '.mkv',
      '.webm',
      '.mts',
      '.mpg',
      '.mpeg',
      '.wmv'
    }.contains(p.extension(path).toLowerCase());

class Fingerprint {
  final int bits;
  final List<int> rgb;
  Fingerprint(this.bits, this.rgb);
  // 比较相邻像素明暗变化，并用颜色误差排除纯色不同的图片。
  bool near(Fingerprint other) {
    var diff = bits ^ other.bits;
    for (var i = 0; diff != 0; i++) {
      if (i >= 5) return false;
      diff &= diff - 1;
    }
    var delta = 0;
    for (var i = 0; i < rgb.length; i++) {
      delta += (rgb[i] - other.rgb[i]).abs();
    }
    return delta <= rgb.length * 18;
  }
}

Future<Uint8List> preview(String path) async {
  if (Platform.isMacOS) {
    return (await systemChannel.invokeMethod<Uint8List>('thumbnail', path))!;
  }
  if (await File(path).length() > 50000000) throw tr('文件过大', 'File too large');
  return File(path).readAsBytes();
}

Future<Fingerprint> fingerprint(Uint8List data) async {
  final codec =
      await ui.instantiateImageCodec(data, targetWidth: 9, targetHeight: 8);
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      var bits = 0;
      final rgb = <int>[];
      int light(int i) => bytes[i] * 3 + bytes[i + 1] * 6 + bytes[i + 2];
      for (var i = 0; i < 72; i++) {
        rgb.addAll(bytes.getRange(i * 4, i * 4 + 3));
        if (i % 9 != 8) {
          bits = (bits << 1) | (light(i * 4) > light(i * 4 + 4) ? 1 : 0);
        }
      }
      return Fingerprint(bits, rgb);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

class MediaPanel extends StatefulWidget {
  final String root;
  const MediaPanel(this.root, {super.key});
  @override
  State<MediaPanel> createState() => _MediaState();
}

class _MediaState extends State<MediaPanel> {
  final videos = <(String, int)>[];
  final pairs = <List<String>>[];
  int photos = 0, errors = 0;
  bool running = true, video = false, stop = false;
  @override
  void initState() {
    super.initState();
    scanMedia();
  }

  Future<void> scanMedia() async {
    final stack = <String>[];
    try {
      stack.add(await Directory(widget.root).resolveSymbolicLinks());
    } catch (_) {
      errors++;
    }
    final groups = <int, List<(Fingerprint, List<String>)>>{};
    // 64 位拆成六段，差异不超过五位的图片必有一段相同，减少大相册逐对比较。
    Iterable<int> keys(int bits) sync* {
      for (var i = 0; i < 6; i++) {
        yield i * 2048 + ((bits >>> (i * 11)) & 2047);
      }
    }

    final watch = Stopwatch()..start();
    while (mounted && !stop && stack.isNotEmpty) {
      final dir = stack.removeLast();
      if (protectedMedia(dir)) {
        errors++;
        continue;
      }
      try {
        await for (final file in Directory(dir).list(followLinks: false)) {
          if (!mounted || stop) return finish();
          if (file is Directory) {
            if (!p.basename(file.path).startsWith('.')) stack.add(file.path);
            continue;
          }
          if (file is! File) continue;
          final path = file.path;
          try {
            if (const {'.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif'}
                .contains(p.extension(path).toLowerCase())) {
              final key = await fingerprint(await preview(path));
              photos++;
              List<String>? match;
              final buckets = keys(key.bits)
                  .map((index) => groups.putIfAbsent(index, () => []))
                  .toList();
              search:
              for (final bucket in buckets) {
                for (final (sample, paths) in bucket) {
                  if (key.near(sample)) {
                    match = paths;
                    break search;
                  }
                }
              }
              if (match == null) {
                final group = (key, [path]);
                for (final bucket in buckets) {
                  bucket.add(group);
                }
              } else {
                match.add(path);
                if (match.length == 2) pairs.add(match);
              }
            } else if (bigVideo(path, 100000000)) {
              final n = await file.length();
              if (bigVideo(path, n)) videos.add((path, n));
            }
          } catch (_) {
            errors++;
          }
          if (mounted && watch.elapsedMilliseconds > 350) {
            setState(() {});
            watch.reset();
          }
        }
      } catch (_) {
        errors++;
      }
    }
    finish();
  }

  void finish() {
    if (mounted) {
      setState(() {
        running = false;
        videos.sort((a, b) => b.$2.compareTo(a.$2));
      });
    }
  }

  Future<void> reveal(String path) async {
    try {
      final result = await Process.run(
          Platform.isMacOS ? '/usr/bin/open' : 'explorer.exe',
          Platform.isMacOS ? ['-R', path] : ['/select,', path]);
      if (Platform.isMacOS && result.exitCode != 0) {
        throw tr('无法定位', 'Cannot locate');
      }
    } catch (_) {
      if (mounted) await Clipboard.setData(ClipboardData(text: path));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          backgroundColor: surface,
          title: Text(tr('照片与视频', 'Photos & video')),
          content: SizedBox(
              width: 740,
              height: 440,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.root,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted, fontSize: 12)),
                    SizedBox(height: 12),
                    Row(children: [
                      ChoiceChip(
                          label: Text(tr('相似照片  ${pairs.length} 组',
                              'Similar photos  ${pairs.length} groups')),
                          selected: !video,
                          onSelected: (_) => setState(() => video = false)),
                      SizedBox(width: 10),
                      ChoiceChip(
                          label: Text(tr('大视频  ${videos.length} 个',
                              'Large videos  ${videos.length} items')),
                          selected: video,
                          onSelected: (_) => setState(() => video = true)),
                      const Spacer(),
                      Text(
                          tr('已比对 $photos 张 · 异常或跳过 $errors',
                              'Checked $photos photos · Skipped $errors'),
                          style: TextStyle(fontSize: 12, color: muted))
                    ]),
                    SizedBox(height: 12),
                    if (running) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                        child: (video ? videos.isEmpty : pairs.isEmpty)
                            ? Center(
                                child: Text(running
                                    ? tr('正在本地分析…', 'Scanning locally…')
                                    : video
                                        ? tr('未发现 ≥ 100 MB 的视频',
                                            'No matches ≥ 100 MB videos')
                                        : tr('未发现相似照片',
                                            'No similar photos found')))
                            : ListView.builder(
                                key: ValueKey(video),
                                itemCount: video ? videos.length : pairs.length,
                                itemBuilder: (_, i) {
                                  if (video) {
                                    final (path, n) = videos[i];
                                    return ListTile(
                                        leading: Icon(Icons.movie_outlined,
                                            color: teal),
                                        title: Text(p.basename(path)),
                                        subtitle: Text(path,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                        trailing: Text(size(n)),
                                        onTap: () => reveal(path));
                                  }
                                  final group = pairs[i];
                                  return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            tr('第 ${i + 1} 组 · ${group.length} 张',
                                                'Group  ${i + 1} groups · ${group.length} photos'),
                                            style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14)),
                                        SizedBox(
                                            height: 168,
                                            child: ListView.builder(
                                                scrollDirection:
                                                    Axis.horizontal,
                                                itemCount: group.length,
                                                itemBuilder: (_, j) =>
                                                    PhotoTile(
                                                        group[j], reveal)))
                                      ]);
                                })),
                    Text(
                        video
                            ? tr('≥ 100 MB · 点击定位文件',
                                '≥ 100 MB · Click to reveal')
                            : tr('按画面近似度分组，需人工核对。点击图片定位文件，跳过系统照片图库。',
                                'Grouped by visual similarity, Review manually. Click to reveal, System libraries skipped. '),
                        style: TextStyle(fontSize: 12, color: muted))
                  ])),
          actions: [
            if (running)
              TextButton(
                  onPressed: () => setState(() => stop = true),
                  child: Text(tr('停止扫描', 'Stop'))),
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(tr('完成', 'Done')))
          ]);
}

class PhotoTile extends StatefulWidget {
  final String path;
  final void Function(String) reveal;
  const PhotoTile(this.path, this.reveal, {super.key});
  @override
  State<PhotoTile> createState() => _PhotoState();
}

class _PhotoState extends State<PhotoTile> {
  late final data = preview(widget.path);
  @override
  Widget build(BuildContext context) => Tooltip(
      message: widget.path,
      child: InkWell(
          onTap: () => widget.reveal(widget.path),
          child: SizedBox(
              width: 178,
              child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(children: [
                    Expanded(
                        child: FutureBuilder(
                            future: data,
                            builder: (_, snap) => snap.hasData
                                ? Image.memory(snap.data!,
                                    cacheWidth: 320, fit: BoxFit.contain)
                                : Icon(Icons.image_outlined))),
                    Text(p.basename(widget.path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12))
                  ])))));
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'rules.dart';
import 'scan.dart';

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) =>
      const Row(mainAxisSize: MainAxisSize.min, children: [
        Image(image: AssetImage('assets/diskwisp.png'), width: 40, height: 40),
        SizedBox(width: 10),
        Flexible(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('DiskWisp',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                        letterSpacing: -0.5))))
      ]);
}

class FileMark extends StatelessWidget {
  final Item item;
  final Widget fallback;
  final double side;
  const FileMark(this.item, this.side, this.fallback, {super.key});
  static const channel = MethodChannel('diskwisp/icons');
  static final cache = <String, Future<Uint8List?>>{};
  static Future<Uint8List?> load(String path) async {
    try {
      return await channel.invokeMethod<Uint8List>('file', path);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isMacOS) return fallback;
    final path = canonical(item.path);
    if (!item.folder && !path.contains('.app/') && !path.endsWith('.app')) {
      return fallback;
    }
    if (cache.length > 512) cache.clear();
    return FutureBuilder<Uint8List?>(
        key: ValueKey(path),
        future: cache.putIfAbsent(path, () => load(path)),
        builder: (_, snap) => Tooltip(
            message: p.basename(path),
            child: snap.hasData
                ? Image.memory(snap.data!,
                    width: side,
                    height: side,
                    filterQuality: FilterQuality.high)
                : fallback));
  }
}

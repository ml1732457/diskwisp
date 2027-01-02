import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'disk.dart';
import 'rules.dart';

final protectionFile = File(p.join(home, '.diskwisp-protected.json'));
String normalized(String path) =>
    canonical(p.normalize(p.absolute(path))).toLowerCase();
bool overlaps(String first, String second) {
  final a = normalized(first), b = normalized(second);
  return a == b || p.posix.isWithin(a, b) || p.posix.isWithin(b, a);
}

class Protection {
  static List<String> paths = [];
  static bool invalid = false;
  static void load() {
    try {
      paths = protectionFile.existsSync()
          ? (jsonDecode(protectionFile.readAsStringSync()) as List)
              .cast<String>()
              .toList()
          : [];
      if (paths.any((path) => !p.isAbsolute(path))) {
        throw const FormatException();
      }
      invalid = false;
    } catch (_) {
      invalid = true;
    }
  }

  static bool blocks(String path) =>
      invalid || paths.any((entry) => overlaps(path, entry));
  static void save(List<String> next) {
    if (invalid) throw '保护名单读取失败，请先检查配置文件';
    final temp =
        File('${protectionFile.path}.${DateTime.now().microsecondsSinceEpoch}');
    temp.createSync(exclusive: true);
    temp.writeAsStringSync(jsonEncode(next), flush: true);
    temp.renameSync(protectionFile.path);
    paths = next;
  }
}

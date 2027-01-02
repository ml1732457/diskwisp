import 'dart:io';
import 'disk.dart';

enum Group {
  dev('开发环境'),
  apps('应用程序'),
  personal('个人文件'),
  data('应用数据'),
  system('系统文件'),
  cache('缓存与日志'),
  other('未归类');

  final String label;
  const Group(this.label);
}

enum Risk {
  protect('建议保留'),
  review('人工核实'),
  build('通常可重建'),
  fetch('可能需下载'),
  unknown('用途未知');

  final String label;
  const Risk(this.label);
}

typedef Rule = ({Group group, String title, Risk risk, String note});
const unknown = (
  group: Group.other,
  title: '未识别路径',
  risk: Risk.unknown,
  note: '缺少能证明用途的规则，请保留并核实来源。'
);
String canonical(String path) {
  if (Platform.isWindows) return path.replaceAll('\\', '/').toLowerCase();
  if (path == '/System/Volumes/Data') return '/';
  if (path.startsWith('/System/Volumes/Data/')) return path.substring(20);
  return path;
}

const quickRoot = '智能扫描';
final quickPaths = Platform.isMacOS
    ? ['Library/Caches', 'Library/Logs']
    : [
        'AppData/Local/Temp',
        'AppData/Local/CrashDumps',
        'AppData/Local/Google/Chrome/User Data/Default/Cache',
        'AppData/Local/Microsoft/Edge/User Data/Default/Cache'
      ];
final quickFolders = quickPaths
    .map((x) => [home, ...x.split('/')].join(Platform.pathSeparator))
    .toList();

Map<String, Rule> makeRules() {
  final result = <String, Rule>{};
  void add(String path, Group group, String title, Risk risk, String note) {
    result[canonical(
            path.replaceFirst('~', home).replaceFirst('C:/', systemRoot))] =
        (group: group, title: title, risk: risk, note: note);
  }

  for (final pair in {
    'Desktop': '桌面',
    'Downloads': '下载',
    'Documents': '文稿',
    'Pictures': '图片',
    'Movies': '影片',
    'Videos': '视频',
    'Music': '音乐',
    'OneDrive': 'OneDrive'
  }.entries) {
    add('~/${pair.key}', Group.personal, pair.value, Risk.protect,
        '可能包含唯一副本或同步文件，变更可能传播至其他设备。');
  }
  for (final path in [
    '~/.ssh',
    '~/.gnupg',
    '~/Library/Keychains',
    '~/Library/MobileDevice',
    '~/.aws'
  ]) {
    add(path, Group.system, '凭据与签名资料', Risk.protect,
        '可能包含密钥、证书或设备配置，丢失后可能无法恢复。');
  }
  for (final path in Platform.isMacOS
      ? ['/Applications', '~/Applications']
      : ['C:/Program Files', 'C:/Program Files (x86)']) {
    add(path, Group.apps, '已安装软件', Risk.protect, '程序及其组件可能互相依赖，手动移除会影响运行。');
  }
  for (final path in Platform.isMacOS
      ? ['/System', '/private', '/usr', '/Library']
      : ['C:/Windows', 'C:/ProgramData', 'C:/System Volume Information']) {
    add(path, Group.system, '系统与共享资源', Risk.protect, '系统服务或多个程序可能依赖这些文件。');
  }
  for (final path in Platform.isMacOS
      ? [
          '~/Library',
          '~/Library/Containers',
          '~/Library/Application Support',
          '~/Library/Group Containers'
        ]
      : ['~/AppData', '~/AppData/Local', '~/AppData/Roaming']) {
    add(path, Group.data, '应用配置与数据', Risk.protect, '可能包括登录状态、聊天记录、数据库或未同步文档。');
  }
  for (final path in quickFolders) {
    add(path, Group.cache, '缓存与诊断记录', Risk.review,
        '仅根据上级目录识别。可能仍在使用或含离线内容、排障记录。');
  }
  void dev(String path, String name, Risk risk, String note) =>
      add('~/$path', Group.dev, name, risk, note);
  dev('.gradle', 'Gradle', Risk.protect, '包含构建设置，可能存有私有仓库凭据。');
  dev('.gradle/caches', 'Gradle 依赖缓存', Risk.fetch, '离线构建可能失败，需确认依赖源仍可用。');
  dev('.gradle/wrapper/dists', 'Gradle 发行包', Risk.fetch, '不同项目可能锁定不同版本。');
  dev('.cocoapods/repos', 'CocoaPods 索引', Risk.review,
      '可能存在私有仓库或未提交修改，不能假定能重新下载。');
  dev('Library/Developer', 'Apple 开发工具', Risk.review, '可能包含调试、构建与测试资料。');
  dev('Library/Developer/Xcode/DerivedData', 'Xcode 编译数据', Risk.build,
      '编译产物通常可以重建，但需检查本地依赖修改和自定义产物。');
  dev('Library/Developer/Xcode/Archives', 'Xcode 归档', Risk.protect,
      '历史发布包与 dSYM 可能是崩溃符号化的唯一依据。');
  dev('Library/Developer/CoreSimulator/Devices', '模拟器数据', Risk.protect,
      '可能包含应用沙盒、登录配置和测试记录。');
  dev('Library/Developer/Xcode/iOS DeviceSupport', '真机调试符号', Risk.review,
      '旧设备调试可能仍依赖这些符号。');
  for (final path in [
    'Library/Android/sdk',
    'AppData/Local/Android/Sdk',
    'fvm/versions',
    '.pub-cache',
    'AppData/Local/Pub/Cache',
    '.npm',
    'AppData/Local/npm-cache'
  ]) {
    dev(path, path.split('/').last, Risk.review, '可能有工程锁定特定版本，尚未核实依赖关系与下载来源。');
  }
  for (final pair in moreCaches.entries) {
    final key = canonical('$home/${pair.key}');
    result[key] = buildCache(key) ??
        (
          group: Group.dev,
          title: pair.value,
          risk: Risk.protect,
          note: '仅分析，保留本地模型、工具依赖和离线内容。'
        );
  }
  return result;
}

// 只匹配具体工具的可再生成目录，避免把整个工程、依赖仓库或归档作为清理项。
final Map<String, String> moreCaches = {
  if (Platform.isMacOS) ...{
    'Library/Caches/Homebrew': 'Homebrew',
    'Library/Caches/pip': 'pip',
    'Library/Caches/CocoaPods': 'CocoaPods',
    'Library/Caches/org.swift.swiftpm': 'SwiftPM',
    'Library/Caches/uv': 'uv',
    'Library/Caches/ms-playwright': 'Playwright'
  },
  if (Platform.isWindows) ...{
    'AppData/Local/pip/Cache': 'pip',
    'AppData/Local/uv/cache': 'uv',
    'AppData/Local/ms-playwright': 'Playwright',
    'AppData/Local/Yarn/Cache': 'Yarn'
  },
  '.cache/puppeteer': 'Puppeteer',
  '.bun/install/cache': 'Bun',
  '.cargo/registry/cache': 'Cargo',
  '.cache/huggingface/hub': 'Hugging Face 模型',
  '.ollama/models': 'Ollama 模型'
};
Rule? buildCache(String path) {
  final root = canonical(home);
  final key = canonical(path);
  if (!key.startsWith('$root/')) return null;
  final rel = key.substring(root.length + 1);
  if (!rel.startsWith('Library/Caches/') &&
      !rel.startsWith('Library/Developer/') &&
      !rel.startsWith('.gradle/')) {
    for (final pair in moreCaches.entries) {
      if (rel == canonical(pair.key) &&
          ['pip', 'Yarn', 'Cargo', 'Puppeteer', 'Playwright']
              .contains(pair.value)) {
        return (
          group: Group.dev,
          title: pair.value,
          risk: Risk.fetch,
          note: '离线运行可能受影响，必须单独勾选并确认下载来源。'
        );
      }
    }
  }
  Rule build(String title, String note) =>
      (group: Group.dev, title: title, risk: Risk.build, note: note);
  if (rel.startsWith('.gradle/wrapper/dists/') &&
      wrapperPattern.hasMatch(rel.substring('.gradle/wrapper/dists/'.length))) {
    return (
      group: Group.dev,
      title: 'Gradle · ${rel.split('/').last}',
      risk: Risk.fetch,
      note: '保留最新两个稳定版本。旧项目再次构建时可能需要联网下载。'
    );
  }
  final xcode = RegExp(
          r'^Library/Developer/Xcode/DerivedData/([^/]+)/(Index\.noindex|Logs|Build/Intermediates\.noindex)$')
      .firstMatch(rel);
  if (xcode != null) {
    final project = xcode[1]!.replaceFirst(RegExp(r'-[a-z]{28}$'), '');
    final label = switch (xcode[2]) {
      'Logs' => '构建日志',
      'Index.noindex' => '索引',
      _ => '编译中间文件'
    };
    return build('Xcode · $project · $label',
        label == '构建日志' ? '清理后无法查看旧构建日志。' : '下次构建或索引将更慢。保留源代码、归档和依赖。');
  }
  if (rel == 'Library/Developer/Xcode/DerivedData/ModuleCache.noindex') {
    return build('Xcode · 模块缓存', '下次编译将重建模块。');
  }
  if (RegExp(
          r'^\.gradle/caches/\d+(\.\d+)+/(kotlin-dsl|groovy-dsl|scripts|generated-gradle-jars)$')
      .hasMatch(rel)) {
    return build('Gradle · ${rel.split('/').skip(2).join(' / ')}',
        '构建脚本需要重新编译，保留依赖与发行包。');
  }
  if (RegExp(r'^\.gradle/daemon/\d+(\.\d+)+/daemon-\d+\.out\.log$')
      .hasMatch(rel)) {
    return (
      group: Group.dev,
      title: 'Gradle · ${rel.split('/').last}',
      risk: Risk.review,
      note: '历史运行日志，清理后无法用于排障。'
    );
  }
  if (rel ==
      (Platform.isWindows
          ? 'appdata/local/npm-cache/_cacache'
          : '.npm/_cacache')) {
    return (
      group: Group.dev,
      title: 'npm · 包缓存',
      risk: Risk.fetch,
      note: '离线安装可能失败，需确认软件源可访问。'
    );
  }
  return null;
}

final _sensitive = RegExp(
    r'^(\.ssh|\.aws|\.gnupg|\.git|\.env(\..*)?|id_rsa|keychains?|credentials|login data|cookies|wallet|passwords|bookmarks|.*\.(key|pem|p12|pfx|keychain-db|mobileprovision|kdbx|keystore|jks|xcarchive|photoslibrary|docx?|xlsx?|pptx?))$',
    caseSensitive: false);
bool sensitive(String path) =>
    canonical(path).split('/').any(_sensitive.hasMatch);

// 仅识别稳定版 Wrapper，bin 和 all 同一个版本共同保留。
final wrapperPattern = RegExp(r'^gradle-(\d+(?:\.\d+){1,2})-(?:bin|all)$');
Set<String> latestWrappers(Iterable<String> names) {
  final versions = names
      .map((s) => wrapperPattern.firstMatch(s)?[1])
      .whereType<String>()
      .toSet()
      .toList();
  versions.sort((a, b) {
    final x = a.split('.').map(int.parse).toList(),
        y = b.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      final diff = (i < y.length ? y[i] : 0) - (i < x.length ? x[i] : 0);
      if (diff != 0) return diff;
    }
    return 0;
  });
  return versions.take(2).toSet();
}

bool protectedWrapper(String path) {
  final match = wrapperPattern.firstMatch(canonical(path).split('/').last);
  if (match == null || !canonical(path).contains('/.gradle/wrapper/dists/')) {
    return false;
  }
  final parent = Directory(path).parent;
  final names = parent
      .listSync(followLinks: false)
      .whereType<Directory>()
      .map((e) => canonical(e.path).split('/').last);
  return latestWrappers(names).contains(match[1]);
}

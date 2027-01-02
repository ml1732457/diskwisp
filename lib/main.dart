import 'settings.dart';
import 'media.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'tools_panel.dart';
import 'protection.dart';
import 'issues.dart';
import 'filemark.dart';
import 'cleanup.dart';
import 'package:flutter/services.dart';
import 'landscape.dart';
import 'monitor.dart';
import 'dart:io';
import 'dart:isolate';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'disk.dart';
import 'overview.dart';
import 'rules.dart';
import 'scan.dart';

void main() {
  Protection.load();
  settings.load();
  runApp(ListenableBuilder(
      listenable: settings,
      builder: (context, child) => MaterialApp(
          locale: Locale(settings.english ? 'en' : 'zh'),
          supportedLocales: const [Locale('zh'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          themeMode: settings.mode,
          themeAnimationDuration: Duration.zero,
          theme: look(Brightness.light),
          darkTheme: look(Brightness.dark),
          builder: (context, child) {
            dark = Theme.of(context).brightness == Brightness.dark;
            return child!;
          },
          debugShowCheckedModeBanner: false,
          title: 'DiskWisp',
          home: Dashboard())));
}

ThemeData look(Brightness brightness) => ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff385de0), brightness: brightness),
    scaffoldBackgroundColor: brightness == Brightness.dark
        ? const Color(0xff141824)
        : const Color(0xfff3f6fc),
    fontFamily: Platform.isWindows ? 'Microsoft YaHei UI' : 'PingFang SC');

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  Future<Space?> diskSpace() => Isolate.run(() {
        final disk = Disk.open();
        try {
          return disk.space(systemRoot);
        } finally {
          disk.close();
        }
      });
  late Future<Space?> capacity = diskSpace();
  Report r = Report(systemRoot);
  final history = <(Report, int, Group?, String, double)>[];
  final scroll = ScrollController();
  final search = TextEditingController();
  final selected = <Item>{};
  bool get ready => !busy && r.done && r.failure.isEmpty;
  bool get quick => r.root == quickRoot;
  bool landing = true;
  bool busy = false, stopping = false;
  int page = 0;
  Group? filter;
  SendPort? control;
  ReceivePort? inbox;
  List<String> get titles => [
        tr('空间概览', 'Overview'),
        tr('目录浏览', 'Folders'),
        tr('大文件', 'Large files'),
        tr('资源监视', 'Performance')
      ];
  @override
  void dispose() {
    control?.send(true);
    inbox?.close();
    scroll.dispose();
    search.dispose();
    super.dispose();
  }

  void view(int index, [Group? group]) {
    setState(() {
      selected.clear();
      landing = false;
      if (index == 0) {
        onlySelected = false;
        showReport = false;
        focusGroup = null;
      }
      page = index;
      filter = group;
      search.clear();
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void back() {
    final (old, index, group, query, offset) = history.removeLast();
    setState(() {
      r = old;
      selected.clear();
      landing = false;
      if (index == 0) {
        onlySelected = false;
        showReport = false;
        focusGroup = null;
      }
      page = index;
      filter = group;
      search.text = query;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) {
        scroll.jumpTo(offset.clamp(0, scroll.position.maxScrollExtent));
      }
    });
  }

  Future<void> start(String path, {bool drill = false, int? tab}) async {
    if (busy || !mounted) return;
    if (drill) {
      if (history.length >= 12) history.removeAt(0);
      history.add((
        r,
        page,
        filter,
        search.text,
        scroll.hasClients ? scroll.offset : 0
      ));
    } else if (path != r.root) {
      history.clear();
    }
    view(tab ??
        (drill
            ? 1
            : path == r.root && !landing && page < 3
                ? page
                : 0));
    setState(() {
      onlySelected = false;
      showReport = false;
      focusGroup = null;
      folded.clear();
      busy = true;
      stopping = false;
      r = Report(path);
    });
    final port = ReceivePort();
    inbox = port;
    try {
      await Isolate.spawn(scan, (path, port.sendPort),
          onError: port.sendPort, onExit: port.sendPort);
      await for (final msg in port) {
        if (!mounted) break;
        if (msg == null) break;
        if (msg is SendPort) {
          control = msg;
          if (stopping) control?.send(true);
        } else if (msg is Report) {
          setState(() => r = msg);
        } else if (msg is List) {
          r.failure = msg.first.toString();
        }
      }
    } catch (e) {
      r.failure = e.toString();
    } finally {
      port.close();
      control = null;
      if (mounted) {
        setState(() {
          busy = false;
          stopping = false;
        });
      }
    }
  }

  bool get fresh => !busy && !r.done && r.failure.isEmpty && r.current.isEmpty;
  Future<void> choose() async {
    try {
      final path =
          await getDirectoryPath(confirmButtonText: tr('扫描此目录', 'Scan folder'));
      if (path != null) {
        await start(path == '/' && Platform.isMacOS ? systemRoot : path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('无法选择目录：$e', 'Cannot open folder: $e'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    dark = Theme.of(context).brightness == Brightness.dark;
    if (landing) {
      return Scaffold(
          body: LayoutBuilder(
              builder: (_, box) => Row(children: [
                    if (box.maxWidth >= 810)
                      sidebar(box.maxWidth < 1000 ? 188 : 205),
                    Expanded(child: welcome())
                  ])));
    }
    return Scaffold(
        body: LayoutBuilder(
            builder: (_, box) => Row(children: [
                  if (box.maxWidth >= 810)
                    sidebar(box.maxWidth < 1000 ? 188 : 205),
                  Expanded(
                      child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: box.maxWidth > 1000 ? 30 : 16,
                              vertical: 20),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  if (box.maxWidth < 810)
                                    IconButton(
                                        onPressed: busy
                                            ? null
                                            : () =>
                                                setState(() => landing = true),
                                        icon: Icon(Icons.home_outlined)),
                                  if (box.maxWidth < 810)
                                    PopupMenuButton<int>(
                                        onSelected: view,
                                        itemBuilder: (_) => [
                                              for (int i = 0;
                                                  i < titles.length;
                                                  i++)
                                                PopupMenuItem(
                                                    value: i,
                                                    child: Text(titles[i]))
                                            ]),
                                  if (history.isNotEmpty && page != 3)
                                    IconButton(
                                        tooltip: tr('返回上次结果', 'Back'),
                                        onPressed: busy ? null : back,
                                        icon: Icon(Icons.arrow_back)),
                                  Expanded(
                                      child: Text(
                                          quick && page == 0
                                              ? tr('智能扫描', 'Smart Scan')
                                              : titles[page],
                                          style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 22))),
                                  if (!busy && page != 3 && !fresh)
                                    TextButton.icon(
                                        onPressed: choose,
                                        icon: Icon(
                                            Icons.create_new_folder_outlined,
                                            size: 18),
                                        label:
                                            Text(tr('选择文件夹', 'Choose folder'))),
                                  SizedBox(width: 10),
                                  if (!fresh && (page != 3 || busy))
                                    FilledButton.icon(
                                        onPressed: stopping
                                            ? null
                                            : busy
                                                ? () {
                                                    setState(
                                                        () => stopping = true);
                                                    control?.send(true);
                                                  }
                                                : () => start(r.root),
                                        icon: Icon(
                                            busy
                                                ? Icons.stop_circle_outlined
                                                : Icons.refresh,
                                            size: 18),
                                        label: Text(busy
                                            ? (stopping
                                                ? tr('停止中', 'Stopping')
                                                : tr('停止扫描', 'Stop'))
                                            : tr('重新扫描', 'Rescan')))
                                ]),
                                SizedBox(height: 6),
                                if (!fresh && page != 3) ...[
                                  Row(children: [
                                    Icon(busy ? Icons.radar : Icons.circle,
                                        size: busy ? 16 : 9,
                                        color:
                                            busy || r.done && r.failure.isEmpty
                                                ? teal
                                                : Colors.orange),
                                    SizedBox(width: 7),
                                    Text(
                                        busy
                                            ? tr('正在扫描', 'Scanning')
                                            : r.failure.isNotEmpty
                                                ? tr('扫描异常', 'Scan error')
                                                : r.done
                                                    ? tr('扫描结束', 'Complete')
                                                    : tr('已停止 · 部分结果',
                                                        'Stopped · Partial results'),
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold)),
                                    SizedBox(width: 10),
                                    Text(
                                        tr('已统计 ${r.files.toString().replaceAllMapped(RegExp(r"(\d)(?=(\d{3})+$)"), (m) => "${m[1]},")} 个文件',
                                            'Scanned ${r.files.toString().replaceAllMapped(RegExp(r"(\d)(?=(\d{3})+$)"), (m) => "${m[1]},")} files'),
                                        style: TextStyle(
                                            fontSize: 12, color: muted)),
                                    SizedBox(width: 12),
                                    Expanded(
                                        child: Tooltip(
                                            message: busy
                                                ? r.current
                                                : quick
                                                    ? tr('智能扫描', 'Smart Scan')
                                                    : r.root,
                                            child: Text(
                                                busy
                                                    ? tr(
                                                        '正在查看  ·  ${p.basename(r.current)}',
                                                        'Reading  ·  ${p.basename(r.current)}')
                                                    : r.root == systemRoot
                                                        ? tr('系统盘',
                                                            'System drive')
                                                        : quick
                                                            ? tr('智能扫描',
                                                                'Smart Scan')
                                                            : r.root,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    color: muted,
                                                    fontSize: 12)))),
                                    if (r.errors + r.skips + r.duplicates > 0)
                                      TextButton.icon(
                                          onPressed: showIssues,
                                          icon: Icon(Icons.info_outline,
                                              size: 16),
                                          label: Text(tr(
                                              '跳过 ${r.errors + r.skips + r.duplicates} 项',
                                              'Skipped ${r.errors + r.skips + r.duplicates} items'))),
                                  ]),
                                  SizedBox(height: 9),
                                  if (busy)
                                    const LinearProgressIndicator(minHeight: 2),
                                  if (r.failure.isNotEmpty)
                                    Text(local(r.failure),
                                        style: TextStyle(
                                            color: dark
                                                ? Colors.red.shade200
                                                : Colors.red.shade800)),
                                ],
                                SizedBox(height: 12),
                                Expanded(
                                    child: page == 3
                                        ? Monitor()
                                        : fresh
                                            ? welcome()
                                            : result()),
                              ])))
                ])));
  }

  Widget menuItem(IconData icon, String text, VoidCallback? tap,
      {bool active = false}) {
    final color = active
        ? teal
        : tap == null
            ? const Color(0xff929eb0)
            : ink;
    return Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Material(
            color: active ? accentBg : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
                onTap: tap,
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                    height: 37,
                    child: Row(children: [
                      SizedBox(width: 12),
                      SizedBox(
                          width: 22, child: Icon(icon, color: color, size: 20)),
                      SizedBox(width: 10),
                      Expanded(
                          child: Text(text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: color,
                                  fontWeight: active
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  fontSize: 14)))
                    ])))));
  }

  void prefs() =>
      showDialog<void>(context: context, builder: (_) => const SettingsPanel());
  Widget sidebar(double width) => Container(
      width: width,
      color: surface,
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
      child: Column(children: [
        const Brand(),
        const SizedBox(height: 16),
        Expanded(
            child: ListView(children: [
          menuItem(
              Icons.space_dashboard_outlined,
              tr('首页', 'Home'),
              busy
                  ? null
                  : () => setState(() {
                        landing = true;
                        capacity = diskSpace();
                        selected.clear();
                      }),
              active: landing),
          menuItem(
              Icons.radar_rounded,
              tr('智能扫描', 'Smart Scan'),
              busy
                  ? null
                  : () => quick && r.done ? view(0) : start(quickRoot, tab: 0),
              active: !landing && quick && page == 0),
          menuItem(Icons.pie_chart_outline, tr('磁盘分析', 'Disk usage'),
              busy ? null : () => start(systemRoot, tab: 0),
              active: !landing && !quick && page == 0),
          menuItem(Icons.folder_open, tr('选择文件夹', 'Scan folder'),
              busy ? null : choose,
              active: !landing && page == 1),
          menuItem(Icons.person_outline, tr('个人目录', 'Home folder'),
              busy ? null : () => start(home, tab: 0)),
          const Divider(height: 22),
          menuItem(Icons.file_copy_outlined, tr('重复文件', 'Duplicates'),
              busy ? null : () => extra(false)),
          menuItem(Icons.insert_drive_file_outlined, tr('大文件', 'Large files'),
              busy ? null : () => start(home, tab: 2),
              active: !landing && page == 2),
          menuItem(Icons.photo_library_outlined, tr('照片与视频', 'Photos & video'),
              busy ? null : media),
          menuItem(Icons.monitor_heart_outlined, tr('资源监视', 'Performance'),
              busy ? null : () => view(3),
              active: !landing && page == 3),
          const Divider(height: 22),
          menuItem(Icons.shield_outlined, tr('保护名单', 'Exclusions'),
              busy ? null : () => extra(true)),
          menuItem(Icons.restore_rounded, tr('清理记录', 'History'),
              busy ? null : journal),
        ])),
        menuItem(Icons.settings_outlined, tr('设置', 'Settings'), prefs),
      ]));
  Widget welcome() =>
      ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 22), children: [
        Row(children: [
          Expanded(
              child: Text(tr('空间概览', 'Overview'),
                  style: TextStyle(
                      fontSize: 23, fontWeight: FontWeight.w700, color: ink))),
          if (!fresh)
            TextButton.icon(
                onPressed: () => view(0),
                icon: const Icon(Icons.history, size: 18),
                label: Text(tr('上次结果', 'Last scan'))),
          if (MediaQuery.sizeOf(context).width < 810)
            IconButton(
                onPressed: prefs, icon: const Icon(Icons.settings_outlined))
        ]),
        const SizedBox(height: 16),
        Container(
            decoration: BoxDecoration(
                color: surface, borderRadius: BorderRadius.circular(22)),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              Container(
                  height: 214,
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                        Color(0xff121f4e),
                        Color(0xff253b97),
                        Color(0xff5b5bd8)
                      ])),
                  child: Stack(children: [
                    Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        width: 256,
                        child: CustomPaint(painter: Landscape(centered: true))),
                    Positioned(
                        left: 28,
                        top: 30,
                        right: 230,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                  child: Text(tr('智能扫描', 'Smart Scan'),
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 33))),
                              const SizedBox(height: 7),
                              Text(
                                  tr('查找缓存和日志，确认后再清理。',
                                      'Find caches and logs. Review before cleaning.'),
                                  style: const TextStyle(
                                      fontSize: 14, color: Color(0xffdbe7ff))),
                              const SizedBox(height: 22),
                              FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: const Color(0xff203987),
                                      minimumSize: const Size(150, 44)),
                                  onPressed: busy
                                      ? null
                                      : () => start(quickRoot, tab: 0),
                                  icon: const Icon(Icons.radar, size: 19),
                                  label: Text(tr('开始扫描', 'Start scan')))
                            ]))
                  ])),
              Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  child: FutureBuilder(
                      future: capacity,
                      builder: (_, snap) {
                        final s = snap.data;
                        return Column(children: [
                          Row(children: [
                            Icon(Icons.storage_rounded, color: teal, size: 20),
                            const SizedBox(width: 10),
                            Text(tr('系统盘', 'System drive'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            const Spacer(),
                            if (s != null)
                              Text(
                                  tr('剩余 ${size(s.free)} / ${size(s.total)}',
                                      '${size(s.free)} free of ${size(s.total)}'),
                                  style: TextStyle(color: muted))
                          ]),
                          if (s != null && s.total > 0) ...[
                            const SizedBox(height: 9),
                            Row(children: [
                              Expanded(
                                  child: LinearProgressIndicator(
                                      value: 1 - s.free / s.total,
                                      minHeight: 8,
                                      borderRadius: BorderRadius.circular(6),
                                      backgroundColor: line,
                                      color: teal)),
                              const SizedBox(width: 12),
                              Text(percent(s.total - s.free, s.total))
                            ])
                          ]
                        ]);
                      }))
            ])),
        const SizedBox(height: 21),
        Text(tr('常用工具', 'Quick tools'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Row(children: [
          tool(
              Icons.folder_copy_rounded,
              0xff3283ec,
              tr('重复文件', 'Duplicates'),
              tr('比对内容，保留一份', 'Compare copies and keep one'),
              () => extra(false)),
          const SizedBox(width: 14),
          tool(
              Icons.photo_library_rounded,
              0xff885bdd,
              tr('相似照片', 'Similar photos'),
              tr('查看相似照片和大视频', 'Review photos and large videos'),
              media)
        ]),
        const SizedBox(height: 12),
        Row(children: [
          tool(
              Icons.pie_chart_rounded,
              0xffed8736,
              tr('磁盘空间分析', 'Disk usage'),
              tr('逐层查看空间占用', 'Explore folders by size'),
              () => start(systemRoot)),
          const SizedBox(width: 14),
          tool(Icons.speed_rounded, 0xff109d90, tr('性能监控', 'System activity'),
              tr('查看 CPU 和内存排行', 'Inspect CPU and memory'), () => view(3))
        ]),
        if (MediaQuery.sizeOf(context).width < 810)
          Wrap(children: [
            TextButton(onPressed: journal, child: Text(tr('清理记录', 'History'))),
            TextButton(
                onPressed: () => extra(true),
                child: Text(tr('保护名单', 'Exclusions'))),
            TextButton(
                onPressed: choose, child: Text(tr('选择文件夹', 'Scan folder')))
          ])
      ]);
  Widget tool(IconData icon, int rgb, String name, String hint,
          VoidCallback action) =>
      Expanded(
          child: Material(
              color: surface,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  onTap: busy ? null : action,
                  child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Row(children: [
                        Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(13),
                                gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color.lerp(
                                          Color(rgb), Colors.white, .35)!,
                                      Color(rgb)
                                    ])),
                            child: Icon(icon, color: Colors.white, size: 26)),
                        const SizedBox(width: 13),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(name,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600)),
                              Text(hint,
                                  style: TextStyle(color: muted, fontSize: 12))
                            ])),
                        Icon(Icons.chevron_right, color: muted, size: 18)
                      ])))));
  void showIssues() => showDialog<void>(
      context: context,
      barrierColor: const Color(0x50142642),
      builder: (_) => IssuePanel(r));

  List<String> get quickLabels => [
        if (Platform.isMacOS) ...[
          tr('应用缓存', 'App caches'),
          tr('诊断日志', 'Logs'),
          tr('独立缓存', 'Other caches')
        ] else ...[
          tr('临时文件', 'Temporary files'),
          tr('崩溃记录', 'Crash reports'),
          'Chrome',
          'Edge'
        ],
        tr('开发工具', 'Developer tools')
      ];
  int category(Item e) {
    final i = quickFolders.indexWhere((path) => p.isWithin(path, e.path));
    if (i >= 0) return i;
    return e.rule.group == Group.dev
        ? quickLabels.length - 1
        : quickFolders.length;
  }

  String itemName(Item e) => quick && category(e) >= quickFolders.length
      ? local(e.rule.title)
      : p.basename(e.path);
  Widget quickChart() {
    final amounts = List.filled(quickLabels.length, 0);
    for (final item in r.groups.values) {
      final i = category(item);
      if (i >= 0) amounts[i] += item.bytes;
    }
    final labels = quickLabels;
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
                colors: dark
                    ? [soft, accentBg]
                    : [Color(0xffedf4ff), Color(0xffdfebff)])),
        child: Row(children: [
          SizedBox.square(
              dimension: 84,
              child: Stack(alignment: Alignment.center, children: [
                Icon(Icons.bolt_rounded, color: teal, size: 36),
                for (int i = amounts.length - 1; i >= 0; i--)
                  SizedBox.expand(
                      child: CircularProgressIndicator(
                          value: r.bytes == 0
                              ? 0
                              : amounts.take(i + 1).reduce((a, b) => a + b) /
                                  r.bytes,
                          strokeWidth: 9,
                          color: palette[i],
                          backgroundColor:
                              i == amounts.length - 1 ? line : null))
              ])),
          SizedBox(width: 26),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    tr('${r.directories} 个目录  ·  ${(r.elapsedMs / 1000).toStringAsFixed(1)} 秒',
                        '${r.directories} folders  ·  ${(r.elapsedMs / 1000).toStringAsFixed(1)} s'),
                    style: TextStyle(color: muted, fontSize: 13)),
                FittedBox(
                    child: Text(
                        tr('已分析 ${size(r.bytes)}', 'Analyzed ${size(r.bytes)}'),
                        style: TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w800)))
              ])),
          SizedBox(width: 12),
          SizedBox(
              width: 228,
              child: Column(children: [
                for (int i = 0; i < labels.length; i++)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Icon(Icons.circle, color: palette[i], size: 10),
                        SizedBox(width: 8),
                        Text(labels[i], style: TextStyle(fontSize: 13)),
                        const Spacer(),
                        Text(size(amounts[i]),
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        SizedBox(
                            width: 64,
                            child: Text(percent(amounts[i], r.bytes),
                                textAlign: TextAlign.right,
                                style: TextStyle(color: muted, fontSize: 12)))
                      ]))
              ]))
        ]));
  }

  bool onlySelected = false;
  void extra(bool protect) {
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ToolsPanel(protect, (moved) {
              if (!mounted) return;
              setState(() {
                selected.removeWhere((e) => restriction(e) != null);
                history.clear();
                capacity = diskSpace();
                if (r.done && moved) {
                  r.failure = tr('文件或保护规则已变化，请重新扫描',
                      'Files or exclusions changed, Rescan');
                  selected.clear();
                }
              });
            }));
  }

  bool showReport = false;
  int? focusGroup;
  void openList([int? group]) => setState(() {
        focusGroup = group;
        showReport = false;
        onlySelected = false;
        search.clear();
        folded.clear();
      });
  Widget recommendations(List<Item> rows) {
    final available = rows.where((item) => restriction(item) == null);
    final labels = quickLabels;
    final parts = [
      for (int i = 0; i < labels.length; i++)
        rows.where((e) => category(e) == i).toList()
    ];
    return ListView(children: [
      quickChart(),
      SizedBox(height: 18),
      Row(children: [
        Icon(Icons.lightbulb_outline_rounded, color: teal, size: 20),
        SizedBox(width: 8),
        Expanded(
            child: Text(
                ready
                    ? tr(
                        '可选清理 ${size(bytesOf(available))}    ·    受保护 ${size(r.bytes - bytesOf(available))}',
                        'Eligible ${size(bytesOf(available))}    ·    Protected ${size(r.bytes - bytesOf(available))}')
                    : r.failure.isNotEmpty
                        ? tr('结果已失效，请重新扫描', 'Results outdated, Rescan')
                        : tr('正在检查各类占用', 'Checking storage'),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
        FilledButton(
            onPressed: ready ? () => openList() : null,
            child: Text(tr('全部项目', 'All items')))
      ]),
      SizedBox(height: 8),
      for (int i = 0; i < parts.length; i++)
        if (parts[i].isNotEmpty)
          ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Icon(
                  !parts[i].any((e) => restriction(e) == null)
                      ? Icons.lock_outline_rounded
                      : Icons.cleaning_services_outlined,
                  color: palette[i]),
              title: Text('${labels[i]}   ${size(bytesOf(parts[i]))}',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: Text(
                  !parts[i].any((e) => restriction(e) == null)
                      ? tr('受保护 · 仅统计占用', 'Protected · Analysis only')
                      : tr(
                          '可勾选 ${size(bytesOf(parts[i].where((e) => restriction(e) == null)))}，请先退出相关应用',
                          'Eligible ${size(bytesOf(parts[i].where((e) => restriction(e) == null)))}, Quit related apps first'),
                  style: TextStyle(fontSize: 12, color: muted)),
              trailing: TextButton(
                  onPressed: ready ? () => openList(i) : null,
                  child: Text(tr('查看详情', 'Details')))),
      if (ready && r.large.isNotEmpty)
        ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(Icons.insert_drive_file_outlined, color: teal),
            title: Text(
                tr('其中有 ${r.large.length} 个大文件',
                    'Found ${r.large.length} large files'),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: Text(
                tr('当前范围内 ≥ 100 MB，最多展示 100 个',
                    'In scope ≥ 100 MB, up to 100 items'),
                style: TextStyle(fontSize: 12, color: muted)),
            trailing: TextButton(
                onPressed: () => view(2), child: Text(tr('查看详情', 'Details')))),
      if (r.errors > 0)
        TextButton.icon(
            onPressed: showIssues,
            icon: Icon(Icons.info_outline, size: 17),
            label: Text(tr('${r.errors} 项读取失败，统计可能不完整',
                '${r.errors} unreadable, totals may be incomplete')))
    ]);
  }

  final folded = <int>{};
  Widget smartTable(List<Item> rows, String query) {
    final eligible =
        ready ? rows.where((e) => restriction(e) == null).toSet() : <Item>{};
    final bulk = eligible.where(bulkEligible).toSet();
    final hidden = selected.difference(rows.toSet()).length;
    bool? status(Set<Item> group) {
      final count = group.where(selected.contains).length;
      return count == 0
          ? false
          : count == group.length
              ? true
              : null;
    }

    void toggle(Set<Item> group) => setState(() {
          if (status(group) == true) {
            selected.removeAll(group);
          } else {
            selected.addAll(group);
          }
        });
    Widget check(Set<Item> group) => SizedBox(
        width: 40,
        child: Checkbox(
            tristate: true,
            visualDensity: VisualDensity.compact,
            value: status(group),
            onChanged: group.isEmpty ? null : (_) => toggle(group)));
    final groups = [
      for (int i = 0; i < quickLabels.length; i++)
        rows.where((e) => category(e) == i).toList()
    ];
    final entries = <(int, Item?)>[];
    for (int i = 0; i < groups.length; i++) {
      if (focusGroup != null && focusGroup != i) continue;
      if (groups[i].isEmpty) continue;
      entries.add((i, null));
      if (!folded.contains(i)) entries.addAll(groups[i].map((e) => (i, e)));
    }
    Widget values(int bytes) => Row(children: [
          SizedBox(
              width: 72,
              child: Text(percent(bytes, r.bytes),
                  textAlign: TextAlign.end,
                  style: TextStyle(color: muted, fontSize: 12))),
          SizedBox(
              width: 100,
              child: Text(size(bytes),
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          SizedBox(width: 20)
        ]);
    final candidates =
        bytesOf(r.groups.values.where((item) => restriction(item) == null));
    return Column(children: [
      Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
              color: surface, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Row(children: [
              Expanded(
                  child: Text(
                      tr('可选清理 ${size(candidates)}',
                          'Eligible ${size(candidates)}'),
                      style: TextStyle(
                          color: teal,
                          fontSize: 17,
                          fontWeight: FontWeight.bold))),
              Text(tr('受保护 ${size(r.bytes - candidates)}',
                  'Protected ${size(r.bytes - candidates)}'))
            ]),
            const SizedBox(height: 8),
            ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Row(children: [
                  for (var i = 0; i < quickLabels.length; i++)
                    if (r.groups.values
                        .any((e) => category(e) == i && e.bytes > 0))
                      Expanded(
                          flex: bytesOf(
                              r.groups.values.where((e) => category(e) == i)),
                          child: Container(height: 8, color: palette[i]))
                ]))
          ])),
      Row(children: [
        TextButton.icon(
            onPressed: () {
              setState(() {
                onlySelected = false;
                showReport = true;
                focusGroup = null;
                search.clear();
              });
            },
            icon: Icon(Icons.arrow_back, size: 16),
            label: Text(tr('扫描建议', 'Summary'))),
        SizedBox(width: 12),
        Text(
            focusGroup == null
                ? tr('全部项目', 'All items')
                : quickLabels[focusGroup!],
            style: TextStyle(fontWeight: FontWeight.w600))
      ]),
      Row(children: [
        check(bulk),
        TextButton(
            onPressed: bulk.isEmpty ? null : () => toggle(bulk),
            child: Text(tr(
                '${status(bulk) == true ? "取消全选" : query.isEmpty ? "全选常规项" : "全选匹配常规项"} (${bulk.length})',
                '${status(bulk) == true ? "Deselect all" : query.isEmpty ? "Select standard" : "Select matches"} (${bulk.length})'))),
        FilterChip(
            selected: onlySelected,
            label: Text(hidden > 0
                ? tr('仅已选 · 隐藏 $hidden', 'Selected · Hidden $hidden')
                : tr('仅已选', 'Selected')),
            onSelected: (v) => setState(() {
                  onlySelected = v;
                  folded.clear();
                  if (v) {
                    search.clear();
                    focusGroup = null;
                  }
                })),
        const Spacer(),
        SizedBox(
            width: 180,
            height: 34,
            child: TextField(
                controller: search,
                onChanged: (_) => setState(() {
                      folded.clear();
                    }),
                style: TextStyle(fontSize: 13),
                decoration: InputDecoration(
                    hintText: tr('搜索名称或路径', 'Search name or path'),
                    prefixIcon: Icon(Icons.search, size: 18),
                    contentPadding: EdgeInsets.zero,
                    filled: true,
                    fillColor: soft,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none))))
      ]),
      SizedBox(height: 6),
      Container(
          height: 32,
          color: soft,
          child: Row(children: [
            SizedBox(width: 16),
            Expanded(child: Text(tr('项目', 'Item'))),
            Text(tr('占比', 'Share')),
            SizedBox(
                width: 100,
                child: Text(tr('占用空间', 'Size'), textAlign: TextAlign.end)),
            SizedBox(width: 20)
          ])),
      Expanded(
          child: entries.isEmpty
              ? Center(child: Text(tr('没有匹配的项目', 'No matching items')))
              : ListView.builder(
                  controller: scroll,
                  itemCount: entries.length,
                  itemExtent: 40,
                  itemBuilder: (_, index) {
                    final (i, e) = entries[index];
                    if (e == null) {
                      final list = groups[i];
                      return InkWell(
                          onTap: () => setState(() {
                                if (!folded.add(i)) folded.remove(i);
                              }),
                          child: Row(children: [
                            check(list.where(bulk.contains).toSet()),
                            Icon(
                                folded.contains(i)
                                    ? Icons.chevron_right
                                    : Icons.expand_more,
                                size: 18),
                            SizedBox(width: 6),
                            Icon(Icons.circle, size: 9, color: palette[i]),
                            SizedBox(width: 9),
                            Expanded(
                                child: Text(
                                    tr('${quickLabels[i]}  ·  ${list.length}${!list.any(eligible.contains) ? "   受保护" : ""}',
                                        '${quickLabels[i]}  ·  ${list.length}${!list.any(eligible.contains) ? "   Protected" : ""}'),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w600))),
                            values(bytesOf(list))
                          ]));
                    }
                    return Material(
                        color: selected.contains(e) ? accentBg : surface,
                        child: InkWell(
                            onTap: () => detail(e),
                            child: Row(children: [
                              SizedBox(width: 22),
                              eligible.contains(e)
                                  ? check({e})
                                  : Tooltip(
                                      message: restriction(e) != null
                                          ? local(restriction(e)!)
                                          : tr('扫描中', 'Scanning'),
                                      child: SizedBox(
                                          width: 40,
                                          child: Icon(Icons.lock_outline,
                                              size: 15, color: muted))),
                              FileMark(
                                  e,
                                  22,
                                  Icon(
                                      e.folder
                                          ? Icons.folder_rounded
                                          : Icons.description_outlined,
                                      size: 20,
                                      color: e.folder
                                          ? const Color(0xff70a8ef)
                                          : muted)),
                              SizedBox(width: 10),
                              Expanded(
                                  child: Tooltip(
                                      message: e.path,
                                      child: Text(
                                          tr('${eligible.contains(e) && !bulkEligible(e) ? "单选 · " : ""}${itemName(e)}',
                                              '${eligible.contains(e) && !bulkEligible(e) ? "Manual · " : ""}${itemName(e)}'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 13)))),
                              values(e.bytes)
                            ])));
                  })),
      Divider(height: 1, color: line),
      SizedBox(height: 10),
      selectionBar()
    ]);
  }

  Widget result() {
    final source = page == 2
        ? r.large
        : page == 1
            ? r.children.values
            : r.groups.values;
    final query = search.text.trim().toLowerCase();
    final rows = source
        .where((item) =>
            (filter == null || item.rule.group == filter) &&
            (item.path.toLowerCase().contains(query) ||
                local(item.rule.title).toLowerCase().contains(query)))
        .toList()
      ..sort((a, b) => b.bytes.compareTo(a.bytes));
    if (quick && page == 0) {
      if (showReport || !ready) {
        return recommendations(r.groups.values.toList());
      }
      return smartTable(
          rows
              .where((e) =>
                  (!onlySelected || selected.contains(e)) &&
                  (focusGroup == null || category(e) == focusGroup))
              .toList(),
          query);
    }
    return CustomScrollView(controller: scroll, slivers: [
      if (page == 0)
        SliverToBoxAdapter(
            child: Overview(r, (g) => view(0, filter == g ? null : g), filter)),
      SliverToBoxAdapter(
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(children: [
                Expanded(
                    child: Text(
                        page == 2
                            ? tr('≥ 100 MB · 最大 100 项',
                                '≥ 100 MB · Top 100 items')
                            : page == 1
                                ? tr('当前层级', 'This folder')
                                : tr('空间排行', 'Largest first'),
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold))),
                if (filter != null)
                  InputChip(
                      label: Text(local(filter!.label)),
                      onDeleted: () => view(0)),
                SizedBox(width: 12),
                SizedBox(
                    width: 190,
                    height: 36,
                    child: TextField(
                        controller: search,
                        onChanged: (_) => setState(selected.clear),
                        style: TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                            isDense: true,
                            hintText: tr('搜索名称或路径', 'Search name or path'),
                            prefixIcon: Icon(Icons.search, size: 18),
                            contentPadding: EdgeInsets.zero,
                            filled: true,
                            fillColor: soft,
                            border: OutlineInputBorder(
                                borderSide: BorderSide.none,
                                borderRadius: BorderRadius.circular(10)))))
              ]))),
      if (rows.isEmpty)
        SliverToBoxAdapter(
            child: Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        busy
                            ? tr('正在统计文件…', 'Counting files…')
                            : tr('当前范围没有匹配项', 'No matches'),
                        style: TextStyle(color: muted))))),
      SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (_, i) {
            final e = rows[i];
            final g = e.rule.group;
            final color = quick && category(e) >= 0
                ? palette[category(e)]
                : palette[g.index];
            final name = p.basename(e.path);
            return Padding(
                padding: EdgeInsets.zero,
                child: Material(
                    color: selected.contains(e) ? soft : surface,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => detail(e),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 10),
                            child: Row(children: [
                              FileMark(
                                  e,
                                  38,
                                  Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(11),
                                          color: color.withAlpha(26)),
                                      child: Icon(
                                          e.folder
                                              ? icons[g.index]
                                              : Icons.description_outlined,
                                          size: 21,
                                          color: color))),
                              SizedBox(width: 12),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(
                                        !quick &&
                                                page == 0 &&
                                                e.rule != unknown &&
                                                e.rule.title != name
                                            ? '${local(e.rule.title)} · $name'
                                            : name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                        quick && category(e) >= 0
                                            ? tr(
                                                '${quickLabels[category(e)]}  ·  ${e.files} 个文件',
                                                '${quickLabels[category(e)]}  ·  ${e.files} files')
                                            : canonical(e.path)
                                                .replaceFirst(home, '~'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: muted, fontSize: 12))
                                  ])),
                              SizedBox(width: 10),
                              Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                      color:
                                          riskColor(e.rule.risk).withAlpha(16),
                                      borderRadius: BorderRadius.circular(7)),
                                  child: Text(local(e.rule.risk.label),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: riskColor(e.rule.risk)))),
                              SizedBox(
                                  width: 70,
                                  child: Text(percent(e.bytes, r.bytes),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                          color: muted, fontSize: 12))),
                              SizedBox(
                                  width: 100,
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(size(e.bytes),
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold)),
                                        SizedBox(height: 5),
                                        SizedBox(
                                            width: 75,
                                            child: LinearProgressIndicator(
                                                value: r.bytes > 0
                                                    ? e.bytes / r.bytes
                                                    : 0,
                                                backgroundColor: line,
                                                color: color,
                                                minHeight: 3))
                                      ])),
                              SizedBox(width: 10),
                              Icon(Icons.chevron_right, color: muted, size: 18)
                            ])))));
          })
    ]);
  }

  int bytesOf(Iterable<Item> list) => list.fold(0, (n, e) => n + e.bytes);
  Widget selectionBar() => Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
      decoration: BoxDecoration(
          color: accentBg, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Text(
            tr('已选 ${selected.length} 项  ·  ${size(bytesOf(selected))}   /   已分析 ${size(r.bytes)}',
                'Selected ${selected.length} items  ·  ${size(bytesOf(selected))}   /   Analyzed ${size(r.bytes)}'),
            style: TextStyle(fontWeight: FontWeight.w700, color: teal)),
        const Spacer(),
        TextButton(
            onPressed: selected.isEmpty ? null : () => setState(selected.clear),
            child: Text(tr('取消选择', 'Clear'))),
        FilledButton.icon(
            onPressed:
                selected.isEmpty ? null : () => review(selected.toList()),
            icon: Icon(Icons.cleaning_services_outlined, size: 17),
            label: Text(tr('清理预览', 'Review')))
      ]));

  Future<void> media() async {
    final root =
        await getDirectoryPath(confirmButtonText: tr('分析照片与视频', 'Scan media'));
    if (mounted && root != null) {
      await showDialog<void>(
          context: context, builder: (_) => MediaPanel(root));
    }
  }

  Future<void> journal() async {
    var changed = false, working = false;
    var list = Isolate.run(records);
    String message = tr('隔离仍占用磁盘空间。恢复时不会覆盖已有文件。',
        'Quarantined files still use disk space. Restoring never overwrites files. ');
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => PopScope(
                canPop: !working,
                child: AlertDialog(
                    title: Text(tr('清理记录', 'History')),
                    content: SizedBox(
                        width: 650,
                        height: 400,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(local(message),
                                  style: TextStyle(color: teal)),
                              SizedBox(height: 12),
                              Expanded(
                                  child: FutureBuilder(
                                      future: list,
                                      builder: (_, snap) {
                                        if (snap.hasError) {
                                          return Text(
                                              local(explain(snap.error!)));
                                        }
                                        if (!snap.hasData) {
                                          return Center(
                                              child:
                                                  CircularProgressIndicator());
                                        }
                                        final rows = snap.data!;
                                        if (rows.isEmpty) {
                                          return Center(
                                              child: Text(tr('暂无清理记录',
                                                  'No activity yet')));
                                        }
                                        return ListView.separated(
                                            itemCount: rows.length,
                                            separatorBuilder: (_, i) =>
                                                Divider(color: line),
                                            itemBuilder: (_, i) {
                                              final e = rows[i];
                                              return ListTile(
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                  leading: Icon(
                                                      e.recoverable
                                                          ? Icons
                                                              .inventory_2_outlined
                                                          : Icons.history,
                                                      color: teal),
                                                  title: Text(
                                                      '${e.date}   ·   ${size(e.bytes)}   ·   ${local(e.state)}',
                                                      style: TextStyle(
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w600)),
                                                  subtitle: SelectableText(
                                                      e.path,
                                                      style: TextStyle(
                                                          fontSize: 12,
                                                          color: muted)),
                                                  trailing: !e.recoverable
                                                      ? null
                                                      : OutlinedButton(
                                                          onPressed: working
                                                              ? null
                                                              : () async {
                                                                  update(() =>
                                                                      working =
                                                                          true);
                                                                  try {
                                                                    await restore(
                                                                        e);
                                                                    changed =
                                                                        true;
                                                                    message = tr(
                                                                        '已恢复到原位置',
                                                                        'Restored to original location');
                                                                    list = Isolate
                                                                        .run(
                                                                            records);
                                                                  } catch (error) {
                                                                    message =
                                                                        explain(
                                                                            error);
                                                                  }
                                                                  if (ctx
                                                                      .mounted) {
                                                                    update(() =>
                                                                        working =
                                                                            false);
                                                                  }
                                                                },
                                                          child: Text(tr('恢复',
                                                              'Restore'))));
                                            });
                                      }))
                            ])),
                    actions: [
                      TextButton(
                          onPressed: working ? null : () => Navigator.pop(ctx),
                          child: Text(tr('完成', 'Done')))
                    ]))));
    if (changed && mounted) {
      history.clear();
      selected.clear();
      capacity = diskSpace();
      if (!fresh && !landing) {
        await start(r.root);
      } else {
        setState(() => r = Report(systemRoot));
      }
    }
  }

  Future<void> review(List<Item> items) async {
    if (!ready || items.isEmpty) return;
    var stopBatch = false;
    var running = false, finished = false, permanent = false;
    final moved = <Item>[];
    final failures = <String>[];
    int index = 0;
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
              Future<void> execute(bool direct) async {
                if (running || finished) return;
                update(() {
                  permanent = direct;
                  running = true;
                });
                await runBatch(items, () => !ctx.mounted || stopBatch,
                    (e) async {
                  update(() => index++);
                  try {
                    await clean(e, permanent);
                    moved.add(e);
                  } catch (error) {
                    failures.add('${e.path}\n${local(explain(error))}');
                  }
                });
                if (ctx.mounted) {
                  update(() {
                    running = false;
                    finished = true;
                  });
                }
              }

              return PopScope(
                  canPop: !running,
                  child: AlertDialog(
                      backgroundColor: surface,
                      title: Text(finished
                          ? (permanent
                              ? tr('已永久删除 ${moved.length} 项',
                                  'Permanently deleted ${moved.length} items')
                              : tr('已移入${local(destination)} ${moved.length} 项',
                                  'Moved to ${local(destination)} ${moved.length} items'))
                          : running
                              ? tr(
                                  '正在核验并${permanent ? "删除" : "移入${local(destination)}"}  $index / ${items.length}',
                                  'Checking and ${permanent ? "deleting" : "Moving to ${local(destination)}"}  $index / ${items.length}')
                              : tr('确认清理范围', 'Review selection')),
                      content: SizedBox(
                          width: 510,
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    finished
                                        ? tr(
                                            '${size(bytesOf(moved))}   ·   ${failures.length} 项未完成 · ${items.length - index} 项未执行',
                                            '${size(bytesOf(moved))}   ·   ${failures.length} failed · ${items.length - index} not run')
                                        : tr(
                                            '${items.length} 项   ·   ${items.fold<int>(0, (sum, e) => sum + e.files)} 个文件   ·   ${size(bytesOf(items))}',
                                            '${items.length} items   ·   ${items.fold<int>(0, (sum, e) => sum + e.files)} files   ·   ${size(bytesOf(items))}'),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: teal)),
                                SizedBox(height: 12),
                                if (running) const LinearProgressIndicator(),
                                Flexible(
                                    child:
                                        ListView(shrinkWrap: true, children: [
                                  if (!finished)
                                    for (final e in items)
                                      ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          title: SelectableText(e.path,
                                              style: TextStyle(fontSize: 13)),
                                          subtitle: Text(tr(
                                              '${size(e.bytes)} · ${e.folder ? "整个目录" : "文件"} · ${local(e.rule.note)}',
                                              '${size(e.bytes)} · ${e.folder ? "Whole folder" : "File"} · ${local(e.rule.note)}'))),
                                  for (final message in failures)
                                    SelectableText(local(message),
                                        style: TextStyle(
                                            color: Colors.deepOrange,
                                            fontSize: 13)),
                                ])),
                                SizedBox(height: 12),
                                if (!finished && !running) ...[
                                  Text(
                                      tr('请先退出相关应用。选中的目录将连同内容一起清理，离线缓存可能需要重新下载。',
                                          'Quit related apps first. Selected folders include all contents, Offline caches may need downloading again. '),
                                      style:
                                          TextStyle(fontSize: 13, height: 1.6)),
                                  SizedBox(height: 10),
                                  Text(
                                      tr('永久删除会跳过回收流程，无法撤销。',
                                          'Permanent deletion bypasses recovery, This cannot be undone. '),
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xffba3030))),
                                  Text(
                                      tr('移入${local(destination)}可恢复，但仍占磁盘空间。',
                                          'Moving to ${local(destination)} allows recovery, but still uses space. '),
                                      style: TextStyle(
                                          fontSize: 13, color: muted)),
                                ],
                                if (finished)
                                  Text(
                                      permanent
                                          ? (failures.isEmpty
                                              ? tr('已直接删除，实际可用空间以磁盘刷新为准。',
                                                  'Deleted, Refresh for updated free space. ')
                                              : tr('部分项目未完成，目录内容可能已改变，请重新扫描。',
                                                  'Some items failed, Some contents may have changed, Rescan. '))
                                          : tr('隔离后仍占磁盘空间，可在「清理记录」恢复。',
                                              'Quarantine still uses space, Restore from History. '),
                                      style: TextStyle(
                                          fontSize: 13, color: muted)),
                              ])),
                      actions: running
                          ? [
                              TextButton(
                                  onPressed: stopBatch
                                      ? null
                                      : () => update(() => stopBatch = true),
                                  child: Text(stopBatch
                                      ? tr('正在完成当前项', 'Finishing item')
                                      : tr('停止后续清理', 'Stop after this item')))
                            ]
                          : [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: Text(finished
                                      ? tr('完成', 'Done')
                                      : tr('取消', 'Cancel'))),
                              if (!finished) ...[
                                TextButton(
                                    onPressed: () async {
                                      final yes = await showDialog<bool>(
                                          context: ctx,
                                          builder: (d) => AlertDialog(
                                                  title: Text(tr('永久删除，无法恢复',
                                                      'Delete permanently, Cannot undo')),
                                                  content: Text(tr(
                                                      '将直接删除 ${items.length} 项（${size(bytesOf(items))}）。目录中途失败时可能只删除部分内容。',
                                                      'Permanently delete ${items.length} items (${size(bytesOf(items))}). A failure may leave folders partially deleted. ')),
                                                  actions: [
                                                    TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                d, false),
                                                        child: Text(tr(
                                                            '取消', 'Cancel'))),
                                                    FilledButton(
                                                        style: FilledButton
                                                            .styleFrom(
                                                                backgroundColor:
                                                                    Colors.red
                                                                        .shade700),
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                d, true),
                                                        child: Text(tr('确认永久删除',
                                                            'Delete permanently')))
                                                  ]));
                                      if (yes == true && ctx.mounted) {
                                        await execute(true);
                                      }
                                    },
                                    child: Text(
                                        tr('永久删除', 'Delete permanently'),
                                        style: TextStyle(
                                            color: Color(0xffba3030)))),
                                FilledButton.icon(
                                    onPressed: () => execute(false),
                                    icon: Icon(Icons.inventory_2_outlined,
                                        size: 18),
                                    label: Text(tr('移入隔离区', 'Quarantine')))
                              ]
                            ]));
            }));
    if (!mounted || !finished) return;
    setState(() {
      selected.clear();
      capacity = diskSpace();
      if (failures.isNotEmpty) {
        history.clear();
        r.failure =
            tr('部分项目未完成，请重新扫描以更新结果', 'Some items failed, Rescan to refresh');
      }
      if (moved.isEmpty) return;
      history.clear();
      for (final item in moved) {
        r.files -= item.files;
        r.bytes -= item.bytes;
        bool removed(String key) =>
            key == item.path || p.isWithin(item.path, key);
        r.large.removeWhere((e) => removed(e.path));
        for (final map in [r.groups, r.children]) {
          map.removeWhere((key, e) => removed(key));
          for (final e in map.values) {
            if (p.isWithin(e.path, item.path) &&
                (map == r.children || e.rule.group == Group.cache)) {
              e.files -= item.files;
              e.bytes -= item.bytes;
              e.blocked = true;
            }
          }
        }
      }
    });
  }

  void detail(Item e) {
    final color = riskColor(e.rule.risk);
    final ratio = r.bytes == 0 ? 0.0 : e.bytes / r.bytes;
    final incomplete = busy || !r.done || r.errors > 0;
    showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
            backgroundColor: surface,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            child: Container(
                width: 480,
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Row(children: [
                        FileMark(
                            e,
                            32,
                            Icon(
                                e.folder
                                    ? Icons.folder_rounded
                                    : Icons.description_rounded,
                                color: palette[e.rule.group.index],
                                size: 30)),
                        SizedBox(width: 10),
                        Expanded(
                            child: Text(
                                tr('${restriction(e) == null && !bulkEligible(e) ? "单选 · " : ""}${itemName(e)}',
                                    '${restriction(e) == null && !bulkEligible(e) ? "Manual · " : ""}${itemName(e)}'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold))),
                        IconButton(
                            tooltip: tr('关闭', 'Close'),
                            onPressed: () => Navigator.pop(ctx),
                            icon: Icon(Icons.close_rounded, size: 19))
                      ]),
                      SizedBox(height: 8),
                      SelectableText(e.path,
                          style: TextStyle(fontSize: 12, color: muted)),
                      SizedBox(height: 22),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(size(e.bytes),
                                style: TextStyle(
                                    fontSize: 26, fontWeight: FontWeight.bold)),
                            const Spacer(),
                            Text(
                                tr('${e.files} 个文件  ·  占已统计 ${(ratio * 100).toStringAsFixed(1)}%',
                                    '${e.files} files  ·  Share ${(ratio * 100).toStringAsFixed(1)}%'),
                                style: TextStyle(color: muted, fontSize: 12))
                          ]),
                      SizedBox(height: 9),
                      LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                          color: palette[e.rule.group.index],
                          backgroundColor: line),
                      SizedBox(height: 22),
                      Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                              color: color.withAlpha(17),
                              borderRadius: BorderRadius.circular(13)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Icon(Icons.shield_outlined,
                                      color: color, size: 18),
                                  SizedBox(width: 6),
                                  Text(local(e.rule.risk.label),
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: color)),
                                  SizedBox(width: 10),
                                  Expanded(
                                      child: Text(local(e.rule.title),
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: muted, fontSize: 13)))
                                ]),
                                SizedBox(height: 8),
                                Text(local(e.rule.note),
                                    style: TextStyle(height: 1.6, fontSize: 13))
                              ])),
                      SizedBox(height: 14),
                      Text(
                          tr('根据路径判断，未核实备份和项目依赖。',
                                  'Based on path. Backups and dependencies not verified.') +
                              (page == 0
                                  ? tr('已单列的子目录不重复计入。',
                                      ' Separately listed subfolders excluded.')
                                  : '') +
                              (incomplete
                                  ? tr('当前扫描可能不完整。', ' Scan may be incomplete.')
                                  : ''),
                          style: TextStyle(
                              fontSize: 12, color: muted, height: 1.55)),
                      SizedBox(height: 12),
                      if (restriction(e) != null)
                        Text(local(restriction(e)!),
                            style: TextStyle(color: muted, fontSize: 12)),
                      Row(children: [
                        TextButton.icon(
                            icon: Icon(Icons.copy_rounded, size: 16),
                            onPressed: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: e.path));
                              if (mounted && ctx.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content:
                                            Text(tr('已复制完整路径', 'Path copied')),
                                        duration: Duration(seconds: 1)));
                                Navigator.pop(ctx);
                              }
                            },
                            label: Text(tr('复制路径', 'Copy path'))),
                        const Spacer(),
                        if (ready && restriction(e) == null)
                          TextButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                review([e]);
                              },
                              icon: Icon(Icons.delete_outline, size: 17),
                              label: Text(tr('清理预览', 'Review'))),
                        if (e.folder)
                          FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () {
                                      Navigator.pop(ctx);
                                      start(e.path, drill: true);
                                    },
                              icon: Icon(Icons.folder_open, size: 17),
                              label: Text(busy
                                  ? tr('扫描中', 'Scanning')
                                  : tr('深入扫描', 'Explore')))
                      ])
                    ])))));
  }
}

Color riskColor(Risk risk) => switch (risk) {
      Risk.review => dark ? const Color(0xffffc277) : const Color(0xffab670d),
      Risk.protect => dark ? const Color(0xffbbd1ff) : const Color(0xff466694),
      Risk.build => teal,
      Risk.fetch => const Color(0xff7654ab),
      Risk.unknown => muted
    };

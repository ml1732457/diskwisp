import 'media.dart';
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

void main() => runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'DiskWisp',
    theme: ThemeData(
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)))),
        colorScheme: ColorScheme.fromSeed(
            seedColor: teal, primary: teal, surface: Colors.white),
        scaffoldBackgroundColor: const Color(0xffffffff),
        fontFamily: Platform.isWindows ? 'Microsoft YaHei UI' : 'PingFang SC',
        textTheme: ThemeData.light().textTheme.apply(
            bodyColor: ink,
            displayColor: ink,
            fontFamily:
                Platform.isWindows ? 'Microsoft YaHei UI' : 'PingFang SC')),
    home: const Dashboard()));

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
  static const titles = ['空间概览', '目录浏览', '大文件', '资源监视'];
  static const symbols = [
    Icons.pie_chart_outline_rounded,
    Icons.folder_outlined,
    Icons.insert_drive_file_outlined,
    Icons.monitor_heart_outlined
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
        showReport = true;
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
        showReport = true;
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
      showReport = true;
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
      final path = await getDirectoryPath(confirmButtonText: '扫描此目录');
      if (path != null) {
        await start(path == '/' && Platform.isMacOS ? systemRoot : path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('无法选择目录：$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (landing) return Scaffold(body: welcome());
    return Scaffold(
        body: LayoutBuilder(
            builder: (_, box) => Row(children: [
                  if (box.maxWidth >= 810)
                    sidebar(box.maxWidth < 1000 ? 165 : 202),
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
                                        icon: const Icon(Icons.home_outlined)),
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
                                        tooltip: '返回上次结果',
                                        onPressed: busy ? null : back,
                                        icon: const Icon(Icons.arrow_back)),
                                  Expanded(
                                      child: Text(
                                          quick && page == 0
                                              ? '智能扫描'
                                              : titles[page],
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 22))),
                                  if (!busy && page != 3 && !fresh)
                                    TextButton.icon(
                                        onPressed: choose,
                                        icon: const Icon(
                                            Icons.create_new_folder_outlined,
                                            size: 18),
                                        label: const Text('选择文件夹')),
                                  const SizedBox(width: 10),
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
                                            ? (stopping ? '停止中' : '停止扫描')
                                            : '重新扫描'))
                                ]),
                                const SizedBox(height: 6),
                                if (!fresh && page != 3) ...[
                                  Row(children: [
                                    Icon(busy ? Icons.radar : Icons.circle,
                                        size: busy ? 16 : 9,
                                        color:
                                            busy || r.done && r.failure.isEmpty
                                                ? teal
                                                : Colors.orange),
                                    const SizedBox(width: 7),
                                    Text(
                                        busy
                                            ? '正在扫描'
                                            : r.failure.isNotEmpty
                                                ? '扫描异常'
                                                : r.done
                                                    ? '扫描结束'
                                                    : '已停止 · 部分结果',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold)),
                                    const SizedBox(width: 10),
                                    Text(
                                        '已统计 ${r.files.toString().replaceAllMapped(RegExp(r"(\d)(?=(\d{3})+$)"), (m) => "${m[1]},")} 个文件',
                                        style: const TextStyle(
                                            fontSize: 12, color: muted)),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: Tooltip(
                                            message: busy ? r.current : r.root,
                                            child: Text(
                                                busy
                                                    ? '正在查看  ·  ${p.basename(r.current)}'
                                                    : r.root == systemRoot
                                                        ? '系统盘'
                                                        : r.root,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    color: muted,
                                                    fontSize: 12)))),
                                    if (r.errors + r.skips + r.duplicates > 0)
                                      TextButton.icon(
                                          onPressed: showIssues,
                                          icon: const Icon(Icons.info_outline,
                                              size: 16),
                                          label: Text(
                                              '跳过 ${r.errors + r.skips + r.duplicates} 项')),
                                  ]),
                                  const SizedBox(height: 9),
                                  if (busy)
                                    const LinearProgressIndicator(minHeight: 2),
                                  if (r.failure.isNotEmpty)
                                    Text(r.failure,
                                        style:
                                            const TextStyle(color: Colors.red)),
                                ],
                                const SizedBox(height: 12),
                                Expanded(
                                    child: page == 3
                                        ? const Monitor()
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
            : const Color(0xff485970);
    return Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Material(
            color: active ? const Color(0xffe4edff) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
                onTap: tap,
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                    height: 42,
                    child: Row(children: [
                      const SizedBox(width: 12),
                      SizedBox(
                          width: 22, child: Icon(icon, color: color, size: 20)),
                      const SizedBox(width: 10),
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

  Widget sidebar(double width) => Container(
      width: width,
      color: const Color(0xfff5f7fc),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      child: Column(children: [
        const Padding(
            padding: EdgeInsets.only(left: 8, bottom: 20), child: Brand()),
        menuItem(
            Icons.home_outlined,
            '首页',
            busy
                ? null
                : () => setState(() {
                      landing = true;
                      capacity = diskSpace();
                      selected.clear();
                    })),
        menuItem(
            Icons.radar_rounded,
            '智能扫描',
            quick
                ? () => view(0)
                : busy
                    ? null
                    : () => start(quickRoot, tab: 0),
            active: quick && page == 0),
        for (int i = 0; i < titles.length; i++)
          menuItem(
              symbols[i],
              titles[i],
              busy && quick && i == 0
                  ? null
                  : () {
                      if (quick && i == 0) {
                        start(systemRoot, tab: 0);
                        return;
                      }
                      if (fresh && i != 3) {
                        if (i == 1) {
                          choose();
                        } else {
                          start(i == 2 ? home : systemRoot, tab: i);
                        }
                      } else {
                        view(i);
                      }
                    },
              active: page == i && !(quick && i == 0)),
        const Spacer(),
        const Divider(color: line, height: 20),
        menuItem(Icons.photo_library_outlined, '照片与视频', busy ? null : media),
        menuItem(Icons.restore_rounded, '清理记录', busy ? null : journal),
        menuItem(Icons.storage_rounded, '扫描系统盘',
            busy ? null : () => start(systemRoot, tab: 0)),
        menuItem(Icons.person_outline_rounded, '扫描个人目录',
            busy ? null : () => start(home, tab: 0)),
        const SizedBox(height: 10),
        const Text('DiskWisp  1.0.0', style: TextStyle(color: muted, fontSize: 12))
      ]));

  Widget welcome() => Row(children: [
        Expanded(
            flex: 39,
            child: Container(
                decoration: const BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xfffafdff), Color(0xffedf4ff)])),
                child: Stack(children: [
                  const Positioned(top: 24, left: 26, child: Brand()),
                  Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(height: 16),
                    const SizedBox(
                        width: 300,
                        height: 242,
                        child: CustomPaint(painter: Landscape(centered: true))),
                    const SizedBox(height: 16),
                    const Text('给电脑腾点空间',
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1)),
                    const SizedBox(height: 12),
                    FutureBuilder(
                        future: capacity,
                        builder: (_, snap) {
                          final s = snap.data;
                          return Text(
                              s == null
                                  ? '系统盘'
                                  : '已用 ${percent(s.total - s.free, s.total)}   ·   剩余 ${size(s.free)}',
                              style:
                                  const TextStyle(fontSize: 14, color: muted));
                        }),
                    const SizedBox(height: 36),
                    FilledButton.icon(
                        onPressed: () => start(quickRoot),
                        icon: const Icon(Icons.bolt_rounded, size: 23),
                        label: const Text('智能扫描',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w600)),
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(216, 56),
                            elevation: 5,
                            shadowColor: teal.withAlpha(88))),
                    const SizedBox(height: 15),
                    Text(
                        Platform.isMacOS
                            ? '应用缓存  ·  日志  ·  开发工具'
                            : '临时文件  ·  浏览器缓存  ·  开发工具',
                        style: const TextStyle(fontSize: 12, color: muted))
                  ]))
                ]))),
        Expanded(
            flex: 61,
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 34),
                child: Column(children: [
                  const Spacer(),
                  Row(children: [
                    toolCard(Icons.insert_drive_file_outlined, '大文件查找',
                        '个人目录中 ≥ 100 MB 的文件', () => start(home, tab: 2)),
                    toolCard(
                        Icons.folder_open_rounded, '指定文件夹', '选择目录或外接磁盘', choose)
                  ]),
                  const SizedBox(height: 24),
                  Row(children: [
                    toolCard(Icons.pie_chart_outline_rounded, '磁盘空间分析',
                        '查看系统盘占用分布', () => start(systemRoot)),
                    toolCard(Icons.monitor_heart_outlined, '资源监视',
                        '实时查看 CPU 和内存', () => view(3))
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    toolCard(Icons.photo_library_outlined, '照片与视频', '相似照片与大视频',
                        media),
                    toolCard(
                        Icons.restore_rounded, '清理记录', '查看结果与恢复隔离项', journal),
                  ]),
                  const Spacer(),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (!fresh)
                      TextButton.icon(
                          onPressed: () => view(0),
                          icon: const Icon(Icons.history, size: 17),
                          label: const Text('上次结果')),
                    const SizedBox(width: 12),
                    const Text('DiskWisp  1.0.0',
                        style: TextStyle(color: muted, fontSize: 12))
                  ]),
                  const SizedBox(height: 16)
                ])))
      ]);

  Widget toolCard(
          IconData icon, String title, String hint, VoidCallback action) =>
      Expanded(
          child: InkWell(
              borderRadius: BorderRadius.circular(18),
              hoverColor: const Color(0xfff5f8ff),
              onTap: action,
              child: SizedBox(
                  height: 144,
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 38, color: teal),
                        const SizedBox(height: 12),
                        Text(title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 19)),
                        const SizedBox(height: 7),
                        Text(hint,
                            style: const TextStyle(color: muted, fontSize: 13))
                      ]))));

  void showIssues() => showDialog<void>(
      context: context,
      barrierColor: const Color(0x50142642),
      builder: (_) => IssuePanel(r));

  List<String> get quickLabels => [
        if (Platform.isMacOS) ...[
          '应用缓存',
          '诊断日志',
          '独立缓存'
        ] else ...[
          '临时文件',
          '崩溃记录',
          'Chrome',
          'Edge'
        ],
        '开发工具'
      ];
  int category(Item e) {
    final i = quickFolders.indexWhere((path) => p.isWithin(path, e.path));
    if (i >= 0) return i;
    return e.rule.group == Group.dev
        ? quickLabels.length - 1
        : quickFolders.length;
  }

  String itemName(Item e) => quick && category(e) >= quickFolders.length
      ? e.rule.title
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
            gradient: const LinearGradient(
                colors: [Color(0xffedf4ff), Color(0xffdfebff)])),
        child: Row(children: [
          SizedBox.square(
              dimension: 84,
              child: Stack(alignment: Alignment.center, children: [
                const Icon(Icons.bolt_rounded, color: teal, size: 36),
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
          const SizedBox(width: 26),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    '${r.directories} 个目录  ·  ${(r.elapsedMs / 1000).toStringAsFixed(1)} 秒',
                    style: const TextStyle(color: muted, fontSize: 13)),
                FittedBox(
                    child: Text('已分析 ${size(r.bytes)}',
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w800)))
              ])),
          const SizedBox(width: 12),
          SizedBox(
              width: 228,
              child: Column(children: [
                for (int i = 0; i < labels.length; i++)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Icon(Icons.circle, color: palette[i], size: 10),
                        const SizedBox(width: 8),
                        Text(labels[i], style: const TextStyle(fontSize: 13)),
                        const Spacer(),
                        Text(size(amounts[i]),
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        SizedBox(
                            width: 64,
                            child: Text(percent(amounts[i], r.bytes),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                    color: muted, fontSize: 12)))
                      ]))
              ]))
        ]));
  }

  bool showReport = true;
  int? focusGroup;
  void openList([int? group]) => setState(() {
        focusGroup = group;
        showReport = false;
        selected.clear();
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
      const SizedBox(height: 18),
      Row(children: [
        const Icon(Icons.lightbulb_outline_rounded, color: teal, size: 20),
        const SizedBox(width: 8),
        Expanded(
            child: Text(
                ready
                    ? '可选清理 ${size(bytesOf(available))}    ·    受保护 ${size(r.bytes - bytesOf(available))}'
                    : r.failure.isNotEmpty
                        ? '结果已失效，请重新扫描'
                        : '正在检查各类占用',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600))),
        FilledButton(
            onPressed: ready ? () => openList() : null,
            child: const Text('全部项目'))
      ]),
      const SizedBox(height: 8),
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
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: Text(
                  !parts[i].any((e) => restriction(e) == null)
                      ? '受保护 · 仅统计占用'
                      : '可勾选 ${size(bytesOf(parts[i].where((e) => restriction(e) == null)))}，请先退出相关应用',
                  style: const TextStyle(fontSize: 12, color: muted)),
              trailing: TextButton(
                  onPressed: ready ? () => openList(i) : null,
                  child: const Text('查看详情'))),
      if (ready && r.large.isNotEmpty)
        ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: const Icon(Icons.insert_drive_file_outlined, color: teal),
            title: Text('其中有 ${r.large.length} 个大文件',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text('当前范围内 ≥ 100 MB，最多展示 100 个',
                style: TextStyle(fontSize: 12, color: muted)),
            trailing: TextButton(
                onPressed: () => view(2), child: const Text('查看详情'))),
      if (r.errors > 0)
        TextButton.icon(
            onPressed: showIssues,
            icon: const Icon(Icons.info_outline, size: 17),
            label: Text('${r.errors} 项读取失败，统计可能不完整'))
    ]);
  }

  final folded = <int>{};
  Widget smartTable(List<Item> rows, String query) {
    final eligible =
        ready ? rows.where((e) => restriction(e) == null).toSet() : <Item>{};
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
      if (groups[i].isEmpty && query.isNotEmpty) continue;
      entries.add((i, null));
      if (!folded.contains(i)) entries.addAll(groups[i].map((e) => (i, e)));
    }
    Widget values(int bytes) => Row(children: [
          SizedBox(
              width: 72,
              child: Text(percent(bytes, r.bytes),
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: muted, fontSize: 12))),
          SizedBox(
              width: 100,
              child: Text(size(bytes),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          const SizedBox(width: 20)
        ]);
    return Column(children: [
      Row(children: [
        TextButton.icon(
            onPressed: () {
              setState(() {
                showReport = true;
                focusGroup = null;
                selected.clear();
                search.clear();
              });
            },
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('扫描建议')),
        const SizedBox(width: 12),
        Text(focusGroup == null ? '全部项目' : quickLabels[focusGroup!],
            style: const TextStyle(fontWeight: FontWeight.w600))
      ]),
      Row(children: [
        check(eligible),
        TextButton(
            onPressed: eligible.isEmpty ? null : () => toggle(eligible),
            child: Text(
                '${status(eligible) == true ? "取消全选" : query.isEmpty ? "全选" : "全选匹配项"} (${eligible.length})')),
        const Spacer(),
        SizedBox(
            width: 200,
            height: 34,
            child: TextField(
                controller: search,
                onChanged: (_) => setState(() {
                      selected.clear();
                      folded.clear();
                    }),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                    hintText: '搜索名称或路径',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    contentPadding: EdgeInsets.zero,
                    filled: true,
                    fillColor: const Color(0xfff3f6fb),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none))))
      ]),
      const SizedBox(height: 6),
      Container(
          height: 32,
          color: const Color(0xfff4f6fa),
          child: const Row(children: [
            SizedBox(width: 16),
            Expanded(child: Text('项目')),
            Text('占比'),
            SizedBox(width: 100, child: Text('占用空间', textAlign: TextAlign.end)),
            SizedBox(width: 20)
          ])),
      Expanded(
          child: entries.isEmpty
              ? const Center(child: Text('没有匹配的项目'))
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
                            check(list.where(eligible.contains).toSet()),
                            Icon(
                                folded.contains(i)
                                    ? Icons.chevron_right
                                    : Icons.expand_more,
                                size: 18),
                            const SizedBox(width: 6),
                            Icon(Icons.circle, size: 9, color: palette[i]),
                            const SizedBox(width: 9),
                            Expanded(
                                child: Text(
                                    '${quickLabels[i]}  ·  ${list.length}${!list.any(eligible.contains) ? "   受保护" : ""}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600))),
                            values(bytesOf(list))
                          ]));
                    }
                    return Material(
                        color: selected.contains(e)
                            ? const Color(0xffedf4ff)
                            : Colors.white,
                        child: InkWell(
                            onTap: () => detail(e),
                            child: Row(children: [
                              const SizedBox(width: 22),
                              eligible.contains(e)
                                  ? check({e})
                                  : Tooltip(
                                      message: restriction(e) ?? '扫描中',
                                      child: const SizedBox(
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
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Tooltip(
                                      message: e.path,
                                      child: Text(itemName(e),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              const TextStyle(fontSize: 13)))),
                              values(e.bytes)
                            ])));
                  })),
      const Divider(height: 1, color: line),
      const SizedBox(height: 10),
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
                item.rule.title.toLowerCase().contains(query)))
        .toList()
      ..sort((a, b) => b.bytes.compareTo(a.bytes));
    if (quick && page == 0) {
      if (showReport || !ready) return recommendations(rows);
      return smartTable(
          rows
              .where((e) => focusGroup == null || category(e) == focusGroup)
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
                            ? '≥ 100 MB · 最大 100 项'
                            : page == 1
                                ? '当前层级'
                                : '空间排行',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold))),
                if (filter != null)
                  InputChip(
                      label: Text(filter!.label), onDeleted: () => view(0)),
                const SizedBox(width: 12),
                SizedBox(
                    width: 190,
                    height: 36,
                    child: TextField(
                        controller: search,
                        onChanged: (_) => setState(selected.clear),
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                            isDense: true,
                            hintText: '搜索名称或路径',
                            prefixIcon: const Icon(Icons.search, size: 18),
                            contentPadding: EdgeInsets.zero,
                            filled: true,
                            fillColor: const Color(0xfff4f7f9),
                            border: OutlineInputBorder(
                                borderSide: BorderSide.none,
                                borderRadius: BorderRadius.circular(10)))))
              ]))),
      if (rows.isEmpty)
        SliverToBoxAdapter(
            child: Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(busy ? '正在统计文件…' : '当前范围没有匹配项',
                        style: const TextStyle(color: muted))))),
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
                    color: selected.contains(e)
                        ? const Color(0xfff1f6ff)
                        : Colors.white,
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
                              const SizedBox(width: 12),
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
                                            ? '${e.rule.title} · $name'
                                            : name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                        quick && category(e) >= 0
                                            ? '${quickLabels[category(e)]}  ·  ${e.files} 个文件'
                                            : canonical(e.path)
                                                .replaceFirst(home, '~'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: muted, fontSize: 12))
                                  ])),
                              const SizedBox(width: 10),
                              Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                      color:
                                          riskColor(e.rule.risk).withAlpha(16),
                                      borderRadius: BorderRadius.circular(7)),
                                  child: Text(e.rule.risk.label,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: riskColor(e.rule.risk)))),
                              SizedBox(
                                  width: 70,
                                  child: Text(percent(e.bytes, r.bytes),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                          color: muted, fontSize: 12))),
                              SizedBox(
                                  width: 100,
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(size(e.bytes),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold)),
                                        const SizedBox(height: 5),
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
                              const SizedBox(width: 10),
                              const Icon(Icons.chevron_right,
                                  color: muted, size: 18)
                            ])))));
          })
    ]);
  }

  int bytesOf(Iterable<Item> list) => list.fold(0, (n, e) => n + e.bytes);
  Widget selectionBar() => Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
      decoration: BoxDecoration(
          color: const Color(0xffedf3ff),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Text(
            '已选 ${selected.length} 项  ·  ${size(bytesOf(selected))}   /   已分析 ${size(r.bytes)}',
            style: const TextStyle(fontWeight: FontWeight.w700, color: teal)),
        const Spacer(),
        TextButton(
            onPressed: selected.isEmpty ? null : () => setState(selected.clear),
            child: const Text('取消选择')),
        FilledButton.icon(
            onPressed:
                selected.isEmpty ? null : () => review(selected.toList()),
            icon: const Icon(Icons.cleaning_services_outlined, size: 17),
            label: const Text('清理预览'))
      ]));

  Future<void> media() async {
    final root = await getDirectoryPath(confirmButtonText: '分析照片与视频');
    if (mounted && root != null) {
      await showDialog<void>(
          context: context, builder: (_) => MediaPanel(root));
    }
  }

  Future<void> journal() async {
    var changed = false, working = false;
    var list = Isolate.run(records);
    String message = '隔离仍占用磁盘空间。恢复时不会覆盖已有文件。';
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => PopScope(
                canPop: !working,
                child: AlertDialog(
                    title: const Text('清理记录'),
                    content: SizedBox(
                        width: 650,
                        height: 400,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(message,
                                  style: const TextStyle(color: teal)),
                              const SizedBox(height: 12),
                              Expanded(
                                  child: FutureBuilder(
                                      future: list,
                                      builder: (_, snap) {
                                        if (snap.hasError) {
                                          return Text(explain(snap.error!));
                                        }
                                        if (!snap.hasData) {
                                          return const Center(
                                              child:
                                                  CircularProgressIndicator());
                                        }
                                        final rows = snap.data!;
                                        if (rows.isEmpty) {
                                          return const Center(
                                              child: Text('暂无清理记录'));
                                        }
                                        return ListView.separated(
                                            itemCount: rows.length,
                                            separatorBuilder: (_, i) =>
                                                const Divider(color: line),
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
                                                      '${e.date}   ·   ${size(e.bytes)}   ·   ${e.state}',
                                                      style: const TextStyle(
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w600)),
                                                  subtitle: SelectableText(
                                                      e.path,
                                                      style: const TextStyle(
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
                                                                    message =
                                                                        '已恢复到原位置';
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
                                                          child: const Text(
                                                              '恢复')));
                                            });
                                      }))
                            ])),
                    actions: [
                      TextButton(
                          onPressed: working ? null : () => Navigator.pop(ctx),
                          child: const Text('完成'))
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
                    failures.add('${e.path}\n${explain(error)}');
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
                      backgroundColor: Colors.white,
                      title: Text(finished
                          ? (permanent
                              ? '已永久删除 ${moved.length} 项'
                              : '已移入$destination ${moved.length} 项')
                          : running
                              ? '正在核验并${permanent ? "删除" : "移入$destination"}  $index / ${items.length}'
                              : '确认清理范围'),
                      content: SizedBox(
                          width: 510,
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    finished
                                        ? '${size(bytesOf(moved))}   ·   ${failures.length} 项未完成 · ${items.length - index} 项未执行'
                                        : '${items.length} 项   ·   ${items.fold<int>(0, (sum, e) => sum + e.files)} 个文件   ·   ${size(bytesOf(items))}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: teal)),
                                const SizedBox(height: 12),
                                if (running) const LinearProgressIndicator(),
                                Flexible(
                                    child:
                                        ListView(shrinkWrap: true, children: [
                                  if (!finished)
                                    for (final e in items)
                                      ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          title: SelectableText(e.path,
                                              style: const TextStyle(
                                                  fontSize: 13)),
                                          subtitle: Text(
                                              '${size(e.bytes)} · ${e.folder ? "整个目录" : "文件"} · ${e.rule.note}')),
                                  for (final message in failures)
                                    SelectableText(message,
                                        style: const TextStyle(
                                            color: Colors.deepOrange,
                                            fontSize: 13)),
                                ])),
                                const SizedBox(height: 12),
                                if (!finished && !running) ...[
                                  const Text(
                                      '请先退出相关应用。选中的目录将连同内容一起清理，离线缓存可能需要重新下载。',
                                      style:
                                          TextStyle(fontSize: 13, height: 1.6)),
                                  const SizedBox(height: 10),
                                  const Text('永久删除会跳过回收流程，无法撤销。',
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xffba3030))),
                                  Text('移入$destination可恢复，但仍占磁盘空间。',
                                      style: const TextStyle(
                                          fontSize: 13, color: muted)),
                                ],
                                if (finished)
                                  Text(
                                      permanent
                                          ? (failures.isEmpty
                                              ? '已直接删除，实际可用空间以磁盘刷新为准。'
                                              : '部分项目未完成，目录内容可能已改变，请重新扫描。')
                                          : '隔离后仍占磁盘空间，可在「清理记录」恢复。',
                                      style: const TextStyle(
                                          fontSize: 13, color: muted)),
                              ])),
                      actions: running
                          ? [
                              TextButton(
                                  onPressed: stopBatch
                                      ? null
                                      : () => update(() => stopBatch = true),
                                  child: Text(stopBatch ? '正在完成当前项' : '停止后续清理'))
                            ]
                          : [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: Text(finished ? '完成' : '取消')),
                              if (!finished) ...[
                                TextButton(
                                    onPressed: () async {
                                      final yes = await showDialog<bool>(
                                          context: ctx,
                                          builder: (d) => AlertDialog(
                                                  title:
                                                      const Text('永久删除，无法恢复'),
                                                  content: Text(
                                                      '将直接删除 ${items.length} 项（${size(bytesOf(items))}）。目录中途失败时可能只删除部分内容。'),
                                                  actions: [
                                                    TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                d, false),
                                                        child:
                                                            const Text('取消')),
                                                    FilledButton(
                                                        style: FilledButton
                                                            .styleFrom(
                                                                backgroundColor:
                                                                    Colors.red
                                                                        .shade700),
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                d, true),
                                                        child: const Text(
                                                            '确认永久删除'))
                                                  ]));
                                      if (yes == true && ctx.mounted) {
                                        await execute(true);
                                      }
                                    },
                                    child: const Text('永久删除',
                                        style: TextStyle(
                                            color: Color(0xffba3030)))),
                                FilledButton.icon(
                                    onPressed: () => execute(false),
                                    icon: const Icon(Icons.inventory_2_outlined,
                                        size: 18),
                                    label: const Text('移入隔离区'))
                              ]
                            ]));
            }));
    if (!mounted || !finished) return;
    setState(() {
      selected.clear();
      capacity = diskSpace();
      if (failures.isNotEmpty) {
        history.clear();
        r.failure = '部分项目未完成，请重新扫描以更新结果';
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
            backgroundColor: Colors.white,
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
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(itemName(e),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold))),
                        IconButton(
                            tooltip: '关闭',
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded, size: 19))
                      ]),
                      const SizedBox(height: 8),
                      SelectableText(e.path,
                          style: const TextStyle(fontSize: 12, color: muted)),
                      const SizedBox(height: 22),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(size(e.bytes),
                                style: const TextStyle(
                                    fontSize: 26, fontWeight: FontWeight.bold)),
                            const Spacer(),
                            Text(
                                '${e.files} 个文件  ·  占已统计 ${(ratio * 100).toStringAsFixed(1)}%',
                                style:
                                    const TextStyle(color: muted, fontSize: 12))
                          ]),
                      const SizedBox(height: 9),
                      LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                          color: palette[e.rule.group.index],
                          backgroundColor: line),
                      const SizedBox(height: 22),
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
                                  const SizedBox(width: 6),
                                  Text(e.rule.risk.label,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: color)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Text(e.rule.title,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: muted, fontSize: 13)))
                                ]),
                                const SizedBox(height: 8),
                                Text(e.rule.note,
                                    style: const TextStyle(
                                        height: 1.6, fontSize: 13))
                              ])),
                      const SizedBox(height: 14),
                      Text(
                          '根据路径判断，未核实备份和项目依赖。${page == 0 ? '已单列的子目录不重复计入。' : ''}${incomplete ? '当前扫描可能不完整。' : ''}',
                          style: const TextStyle(
                              fontSize: 12, color: muted, height: 1.55)),
                      const SizedBox(height: 12),
                      if (restriction(e) != null)
                        Text(restriction(e)!,
                            style: const TextStyle(color: muted, fontSize: 12)),
                      Row(children: [
                        TextButton.icon(
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            onPressed: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: e.path));
                              if (mounted && ctx.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('已复制完整路径'),
                                        duration: Duration(seconds: 1)));
                                Navigator.pop(ctx);
                              }
                            },
                            label: const Text('复制路径')),
                        const Spacer(),
                        if (ready && restriction(e) == null)
                          TextButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                review([e]);
                              },
                              icon: const Icon(Icons.delete_outline, size: 17),
                              label: const Text('清理预览')),
                        if (e.folder)
                          FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () {
                                      Navigator.pop(ctx);
                                      start(e.path, drill: true);
                                    },
                              icon: const Icon(Icons.folder_open, size: 17),
                              label: Text(busy ? '扫描中' : '深入扫描'))
                      ])
                    ])))));
  }
}

Color riskColor(Risk risk) => switch (risk) {
      Risk.review => const Color(0xffab670d),
      Risk.protect => const Color(0xff466694),
      Risk.build => teal,
      Risk.fetch => const Color(0xff7654ab),
      Risk.unknown => muted
    };

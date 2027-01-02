import 'settings.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'disk.dart';
import 'filemark.dart';
import 'overview.dart';
import 'rules.dart';
import 'scan.dart';

class IssuePanel extends StatefulWidget {
  final Report report;
  const IssuePanel(this.report, {super.key});
  @override
  State<IssuePanel> createState() => _IssuePanelState();
}

class _IssuePanelState extends State<IssuePanel> {
  final search = TextEditingController();
  int tab = 0;
  String? copied;
  final names = <String, String>{};
  Report get r => widget.report;
  String label(String path) {
    final parts = p.split(p.normalize(path));
    final i = parts.indexOf('Containers');
    if (i >= 0 && i + 1 < parts.length) return parts[i + 1];
    return parts.last;
  }

  String title(String path) {
    final id = label(path);
    return names[id] ??
        (id.startsWith('com.') && id.split('.').length > 2
            ? id.split('.').skip(2).join(' · ')
            : id);
  }

  @override
  void initState() {
    super.initState();
    tab = r.errors > 0
        ? 0
        : r.skips > 0
            ? 1
            : 2;
    if (Platform.isMacOS) loadNames();
  }

  Future<void> loadNames() async {
    final ids = r.issues
        .expand((x) => x)
        .where((x) => x.$1.contains('/Containers/'))
        .map((x) => label(x.$1))
        .toSet()
        .toList();
    try {
      for (int i = 0; i < ids.length && mounted; i += 24) {
        final batch = ids.skip(i).take(24).toList();
        final result = await FileMark.channel
            .invokeMapMethod<String, String>('names', batch);
        if (mounted && result != null && result.isNotEmpty) {
          setState(() => names.addAll(result));
        }
      }
    } on PlatformException {
      return;
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totals = [r.errors, r.skips, r.duplicates];
    final labels = [
      tr('读取失败', 'Unreadable'),
      tr('已跳过', 'Skipped'),
      tr('硬链接去重', 'Hard links')
    ];
    const icons = [
      Icons.lock_outline_rounded,
      Icons.skip_next_outlined,
      Icons.link_rounded
    ];
    final hints = [
      tr('权限不足或文件已变化时，该项目可能未计入占用。',
          'Access denied or file changed, Size may be missing. '),
      tr('扫描会略过符号链接、特殊文件和其他磁盘，避免跨目录重复统计。',
          'Scan skips links, special files and other volumes, to avoid double counting. '),
      tr('多个路径指向同一份文件，空间只计入第一次扫描到的位置。',
          'Multiple paths reference one file, Only the first location is counted. ')
    ];
    final q = search.text.toLowerCase().trim();
    final rows = r.issues[tab]
        .where((e) =>
            q.isEmpty ||
            '${title(e.$1)} ${e.$1} ${e.$2}'.toLowerCase().contains(q))
        .toList();
    return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(
            width: 680,
            height: 545,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.fact_check_outlined, color: teal, size: 23),
                        SizedBox(width: 10),
                        Text(tr('未计入的项目', 'Excluded items'),
                            style: TextStyle(
                                fontSize: 19, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        IconButton(
                            tooltip: tr('关闭', 'Close'),
                            onPressed: () => Navigator.pop(context),
                            icon: Icon(Icons.close_rounded,
                                color: muted, size: 20))
                      ]),
                      SizedBox(height: 12),
                      Row(children: [
                        for (int i = 0; i < 3; i++) ...[
                          if (i != 0) SizedBox(width: 10),
                          Expanded(
                              child: Material(
                                  color: i == tab ? accentBg : soft,
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => setState(() {
                                            tab = i;
                                            search.clear();
                                            copied = null;
                                          }),
                                      child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 13),
                                          child: Row(children: [
                                            Icon(icons[i],
                                                size: 18,
                                                color: tab == i ? teal : muted),
                                            SizedBox(width: 7),
                                            Expanded(
                                                child: Text(labels[i],
                                                    style: TextStyle(
                                                        fontSize: 13,
                                                        color: tab == i
                                                            ? teal
                                                            : muted,
                                                        fontWeight:
                                                            FontWeight.w600))),
                                            Text('${totals[i]}',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        tab == i ? teal : ink,
                                                    fontSize: 16))
                                          ])))))
                        ]
                      ]),
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(hints[tab],
                              style: TextStyle(fontSize: 13, color: muted))),
                      SizedBox(
                          height: 36,
                          child: TextField(
                              controller: search,
                              onChanged: (_) => setState(() {}),
                              style: TextStyle(fontSize: 13),
                              decoration: InputDecoration(
                                  prefixIcon:
                                      Icon(Icons.search_rounded, size: 19),
                                  hintText: tr('搜索应用、路径或原因',
                                      'Search apps, paths or reasons'),
                                  hintStyle: TextStyle(color: muted),
                                  contentPadding: EdgeInsets.zero,
                                  filled: true,
                                  fillColor: soft,
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide.none)))),
                      SizedBox(height: 8),
                      Expanded(
                          child: rows.isEmpty
                              ? Center(
                                  child: Text(
                                      q.isEmpty
                                          ? tr('这类项目为空', 'No entries')
                                          : tr('没有匹配的记录', 'No matches'),
                                      style: TextStyle(color: muted)))
                              : ListView.builder(
                                  key: ValueKey((tab, q)),
                                  itemCount: rows.length,
                                  itemExtent: 60,
                                  itemBuilder: (_, i) {
                                    final (path, reason) = rows[i];
                                    final short = canonical(p.normalize(path))
                                        .replaceFirst(home, '~');
                                    return DecoratedBox(
                                        decoration: BoxDecoration(
                                            border: Border(
                                                bottom: BorderSide(
                                                    color: line, width: .6))),
                                        child: Row(children: [
                                          FileMark(
                                              Item(path, unknown),
                                              34,
                                              Container(
                                                  width: 34,
                                                  height: 34,
                                                  decoration: BoxDecoration(
                                                      color: const Color(
                                                          0xffedf3ff),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              9)),
                                                  child: Icon(icons[tab],
                                                      color: teal, size: 18))),
                                          SizedBox(width: 12),
                                          Expanded(
                                              child: Tooltip(
                                                  message: path,
                                                  child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(title(path),
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                                fontSize: 14,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600)),
                                                        SizedBox(height: 3),
                                                        Text(short,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                                fontSize: 12,
                                                                color: muted))
                                                      ]))),
                                          SizedBox(width: 12),
                                          Text(local(reason),
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: tab == 0
                                                      ? const Color(0xff97601a)
                                                      : muted)),
                                          SizedBox(width: 8),
                                          IconButton(
                                              tooltip: copied == path
                                                  ? tr('已复制', 'Copied')
                                                  : tr('复制完整路径',
                                                      'Copy full path'),
                                              onPressed: () async {
                                                await Clipboard.setData(
                                                    ClipboardData(text: path));
                                                if (mounted) {
                                                  setState(() => copied = path);
                                                }
                                              },
                                              icon: Icon(
                                                  copied == path
                                                      ? Icons.check_rounded
                                                      : Icons.copy_rounded,
                                                  size: 16,
                                                  color: copied == path
                                                      ? teal
                                                      : muted))
                                        ]));
                                  })),
                      Divider(height: 1, color: line),
                      SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                            child: Text(
                                tr('显示 ${rows.length} 项，共 ${totals[tab]} 项${totals[tab] > 500 ? " · 仅保留前 500 条记录" : ""}',
                                    'Showing ${rows.length} items, total ${totals[tab]} items${totals[tab] > 500 ? " · Showing first 500 records" : ""}'),
                                style: TextStyle(color: muted, fontSize: 12))),
                        FilledButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(tr('完成', 'Done')))
                      ])
                    ]))));
  }
}

import 'settings.dart';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'cleanup.dart';
import 'duplicates.dart';
import 'protection.dart';
import 'overview.dart';

class ToolsPanel extends StatefulWidget {
  final bool protect;
  final void Function(bool) invalidate;
  const ToolsPanel(this.protect, this.invalidate, {super.key});
  @override
  State<ToolsPanel> createState() => _Panel();
}

class _Panel extends State<ToolsPanel> {
  late bool protect = widget.protect;
  bool busy = false;
  String message = '';
  Copies? data;
  final keepers = <List<CopyInfo>, CopyInfo>{};
  Future<void> perform(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await task();
    } catch (e) {
      message = explain(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void save(List<String> next) {
    Protection.save(next);
    widget.invalidate(false);
    data = null;
    keepers.clear();
  }

  Future<void> choose() async {
    final folder = await getDirectoryPath(
        confirmButtonText: protect
            ? tr('保护此目录', 'Protect folder')
            : tr('查找重复文件', 'Find duplicates'));
    if (folder == null) return;
    if (protect) {
      save({...Protection.paths, Directory(folder).resolveSymbolicLinksSync()}
          .toList());
      return;
    }
    keepers.clear();
    data = null;
    data = await searchCopies(folder);
  }

  Future<void> move(List<CopyInfo> group, CopyInfo keep, CopyInfo copy) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(tr('隔离这个副本？', 'Quarantine this copy?')),
                content: SingleChildScrollView(
                    child: SelectableText(tr(
                        '保留\n${keep.path}\n\n移入隔离区\n${copy.path}\n\n仅比较文件内容，不比较标签和扩展属性。同步文件夹的变化可能传播到其他设备。隔离仍占空间，可在清理记录恢复。',
                        'Keep\n${keep.path}\n\nQuarantine\n${copy.path}\n\nOnly contents are compared, tags and extended attributes are ignored. Changes may sync to other devices. Quarantine still uses space, Restore from History. '))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(tr('取消', 'Cancel'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(tr('确认隔离', 'Quarantine')))
                ]));
    if (yes != true) return;
    await isolateCopy(keep, copy);
    group.remove(copy);
    if (group.length < 2) data!.groups.remove(group);
    widget.invalidate(true);
    message = tr('已隔离，可在清理记录中恢复。', 'Quarantined, Restore from History. ');
  }

  Widget groupView(List<CopyInfo> group) {
    final keep = keepers[group] ?? group.first;
    return Card(
        elevation: 0,
        color: soft,
        child: ExpansionTile(
            key: ObjectKey(group),
            title: Text(p.basename(keep.path), overflow: TextOverflow.ellipsis),
            subtitle: Text(tr('${group.length} 份 · 每份 ${size(keep.length)}',
                '${group.length} copies · each ${size(keep.length)}')),
            children: [
              for (final e in group)
                ListTile(
                    title:
                        SelectableText(e.path, style: TextStyle(fontSize: 12)),
                    trailing: e == keep
                        ? Text(tr('保留', 'Keep'),
                            style: TextStyle(
                                color: teal, fontWeight: FontWeight.bold))
                        : Row(mainAxisSize: MainAxisSize.min, children: [
                            TextButton(
                                onPressed: busy
                                    ? null
                                    : () => setState(() => keepers[group] = e),
                                child: Text(tr('保留此份', 'Keep this'))),
                            OutlinedButton(
                                onPressed: busy
                                    ? null
                                    : () => perform(() => move(group, keep, e)),
                                child: Text(tr('隔离', 'Quarantine')))
                          ]))
            ]));
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return PopScope(
        canPop: !busy,
        child: AlertDialog(
            backgroundColor: surface,
            title: Row(children: [
              for (final flag in [false, true])
                Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: ChoiceChip(
                        selected: flag == protect,
                        label: Text(flag
                            ? tr('保护名单', 'Exclusions')
                            : tr('重复文件', 'Duplicates')),
                        onSelected: busy
                            ? null
                            : (_) => setState(() {
                                  protect = flag;
                                  message = '';
                                })))
            ]),
            content: SizedBox(
                width: 680,
                height: 380,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          protect
                              ? tr('受保护目录及其内容不会被清理，包含它们的上级目录也无法整批清理。',
                                  'Protected folders and their contents are excluded, Parent folders cannot be removed in bulk. ')
                              : tr('按文件大小筛选，再逐字节比较。跳过链接、隐藏项和部分敏感格式。最多检查 5 万项。',
                                  'Files are grouped by size, then compared byte by byte. Skips links, hidden items and sensitive formats. Limit 5 × 10,000 entries. '),
                          style: TextStyle(fontSize: 13, color: muted)),
                      SizedBox(height: 10),
                      if (busy) const LinearProgressIndicator(),
                      if (message.isNotEmpty || Protection.invalid)
                        Text(
                            Protection.invalid
                                ? tr('无法读取保护名单，已暂停清理',
                                    'Cannot read exclusions, Cleanup paused')
                                : local(message),
                            style: TextStyle(color: teal)),
                      if (!protect && d != null)
                        Text(tr(
                            '比对 ${d.files} 个文件 · ${d.groups.length} 组重复 · 跳过 ${d.skipped} 项${d.truncated ? " · 已达上限" : ""}',
                            'Checked ${d.files} files · ${d.groups.length} duplicate groups · Skipped ${d.skipped} items${d.truncated ? " · Limit reached" : ""}')),
                      Expanded(
                          child: protect
                              ? ListView(children: [
                                  if (Protection.paths.isEmpty)
                                    ListTile(
                                        title: Text(tr('暂无自定义保护目录',
                                            'No excluded folders'))),
                                  for (final path in Protection.paths)
                                    ListTile(
                                        leading: Icon(Icons.shield_outlined,
                                            color: teal),
                                        title: Text(path),
                                        trailing: TextButton(
                                            onPressed: busy
                                                ? null
                                                : () => perform(() async =>
                                                    save([...Protection.paths]
                                                      ..remove(path))),
                                            child: Text(tr('解除保护', 'Remove'))))
                                ])
                              : d == null || d.groups.isEmpty
                                  ? Center(
                                      child: Text(busy
                                          ? tr('正在核对文件内容…', 'Comparing files…')
                                          : d == null
                                              ? tr('选择要检查的本地文件夹',
                                                  'Choose a local folder to check')
                                              : tr('当前没有可处理的重复文件',
                                                  'No duplicates found')))
                                  : ListView.builder(
                                      itemCount: d.groups.length,
                                      itemBuilder: (_, i) =>
                                          groupView(d.groups[i])))
                    ])),
            actions: [
              TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: Text(tr('完成', 'Done'))),
              FilledButton.icon(
                  onPressed: busy ? null : () => perform(choose),
                  icon: Icon(Icons.folder_open),
                  label: Text(protect
                      ? tr('添加保护目录', 'Exclude folder')
                      : tr('选择文件夹', 'Choose folder')))
            ]));
  }
}

Future<Copies> searchCopies(String folder) =>
    Isolate.run(() => findCopies(folder));

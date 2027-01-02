import 'settings.dart';
import 'landscape.dart';
import 'disk.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'rules.dart';
import 'scan.dart';

Color get ink => dark ? const Color(0xffeef1ff) : const Color(0xff182c40);
Color get teal => dark ? const Color(0xff99baff) : const Color(0xff3465df);
Color get muted => dark ? const Color(0xffb3bfd7) : const Color(0xff5d7084);
Color get line => dark ? const Color(0xff383f55) : const Color(0xffe5ecf1);
const palette = [
  Color(0xff3973ed),
  Color(0xff20b2ae),
  Color(0xfff5a54a),
  Color(0xff8c74da),
  Color(0xff59788c),
  Color(0xffde7896),
  Color(0xffabbcca)
];
const icons = [
  Icons.code_rounded,
  Icons.apps_rounded,
  Icons.folder_open,
  Icons.layers_outlined,
  Icons.memory,
  Icons.history,
  Icons.more_horiz
];
String percent(int part, int total) {
  if (total <= 0) return '—';
  final n = 100 * part / total;
  return n > 0 && n < 0.1 ? '<0.1%' : '${n.toStringAsFixed(1)}%';
}

String size(int bytes) {
  var n = bytes.toDouble();
  var i = 0;
  while (n >= 1000 && i < 5) {
    n /= 1000;
    i++;
  }
  return '${n.toStringAsFixed(i == 0 ? 0 : n < 10 ? 2 : 1)} ${[
    'B',
    'KB',
    'MB',
    'GB',
    'TB',
    'PB'
  ][i]}';
}

BoxDecoration get panel => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: line));

class Overview extends StatelessWidget {
  final Report r;
  final Group? filter;
  final ValueChanged<Group> select;
  const Overview(this.r, this.select, this.filter, {super.key});
  @override
  Widget build(BuildContext context) {
    final totals = {for (final g in Group.values) g: 0};
    for (final e in r.groups.values) {
      totals[e.rule.group] = totals[e.rule.group]! + e.bytes;
    }
    final s = r.space;
    final gap = s == null ? 0 : s.total - s.free - r.bytes;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: CustomPaint(
              painter: const Landscape(),
              child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 26, vertical: 19),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            r.root == systemRoot
                                ? tr('系统盘  /  已统计', 'System drive  /  Scanned')
                                : tr('当前范围  /  已统计', 'In scope  /  Scanned'),
                            style: TextStyle(
                                color: muted,
                                fontWeight: FontWeight.w600,
                                fontSize: 13)),
                        Text(size(r.bytes),
                            style: TextStyle(
                                fontSize: 36,
                                letterSpacing: -1.1,
                                fontWeight: FontWeight.w800)),
                        if (s != null)
                          Text(
                              tr('整卷已用 ${percent(s.total - s.free, s.total)}   ·   总容量 ${size(s.total)}   ·   可用 ${size(s.free)}',
                                  'Drive usage ${percent(s.total - s.free, s.total)}   ·   Total ${size(s.total)}   ·   Free ${size(s.free)}'),
                              style: TextStyle(fontSize: 13, color: ink))
                      ])))),
      SizedBox(height: 18),
      ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
              height: 14,
              child: Row(children: [
                if (r.bytes == 0)
                  Expanded(
                      child: ColoredBox(color: line, child: SizedBox.expand())),
                for (final g in Group.values)
                  if (totals[g]! > 0)
                    Expanded(
                        flex:
                            math.max(1, (totals[g]! / r.bytes * 10000).round()),
                        child: Tooltip(
                            message: '${local(g.label)}  ${size(totals[g]!)}',
                            child: InkWell(
                                onTap: () => select(g),
                                child: Container(
                                    decoration: BoxDecoration(
                                        color: palette[g.index],
                                        border: Border(
                                            right: BorderSide(
                                                color: surface,
                                                width: 1.5)))))))
              ]))),
      SizedBox(height: 10),
      LayoutBuilder(
          builder: (_, box) => Wrap(runSpacing: 3, children: [
                for (final g in Group.values)
                  SizedBox(
                      width: box.maxWidth / 4,
                      height: 32,
                      child: Material(
                          color: filter == g
                              ? palette[g.index].withAlpha(28)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                              onTap: () => select(g),
                              borderRadius: BorderRadius.circular(8),
                              child: Row(children: [
                                SizedBox(width: 5),
                                Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                        color: palette[g.index],
                                        shape: BoxShape.circle)),
                                SizedBox(width: 7),
                                Text(local(g.label),
                                    style:
                                        TextStyle(fontSize: 12, color: muted)),
                                SizedBox(width: 7),
                                Flexible(
                                    child: FittedBox(
                                        child: Text(size(totals[g]!),
                                            style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13))))
                              ])))),
                if (s != null)
                  Tooltip(
                      message: tr(
                          '整卷已用空间与已统计文件的差值。包含范围外文件、权限限制、快照等。共享块也可能导致重复统计。',
                          'Used space outside the scan. Includes other folders, restricted items, and snapshots. Shared blocks may count twice. '),
                      child: SizedBox(
                          width: box.maxWidth / 4,
                          height: 32,
                          child: Row(children: [
                            SizedBox(width: 3),
                            Icon(Icons.info_outline, size: 14, color: muted),
                            SizedBox(width: 5),
                            Flexible(
                                child: FittedBox(
                                    child: Text(
                                        tr('整卷差额  ${size(gap)}',
                                            'Difference  ${size(gap)}'),
                                        style: TextStyle(
                                            color: muted, fontSize: 12))))
                          ])))
              ]))
    ]);
  }
}

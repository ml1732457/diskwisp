import 'settings.dart';
import 'usage.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'overview.dart';

typedef Sample = ({String name, int pid, int memory, double cpu});
Future<List<Sample>> sample() async {
  // 只查询进程名与计数器，不采集命令参数。
  final win = Platform.isWindows;
  final output = await Process.run(
      win
          ? (Platform.environment['SystemRoot'] ?? r'C:\Windows') +
              r'\System32\WindowsPowerShell\v1.0\powershell.exe'
          : '/bin/ps',
      win
          ? [
              '-NoProfile',
              '-NonInteractive',
              '-Command',
              r'''[Console]::OutputEncoding=[Text.UTF8Encoding]::new(); Get-CimInstance Win32_PerfFormattedData_PerfProc_Process | Where-Object {$_.IDProcess -gt 0} | ForEach-Object {"$($_.IDProcess) $($_.PercentProcessorTime) $($_.WorkingSet) $($_.Name)"}'''
            ]
          : ['-A', '-o', 'pid=,pcpu=,rss=,comm='],
      stdoutEncoding: const Utf8Codec(allowMalformed: true));
  if (output.exitCode != 0) {
    throw Exception(tr('无法读取系统进程列表', 'Cannot read processes'));
  }
  final rows = <Sample>[];
  final pattern = RegExp(r'^\s*(\d+)\s+([\d.,]+)\s+(\d+)\s+(.+)$');
  for (final line in const LineSplitter().convert(output.stdout as String)) {
    final m = pattern.firstMatch(line);
    if (m == null) continue;
    rows.add((
      pid: int.parse(m[1]!),
      cpu: double.parse(m[2]!.replaceAll(',', '.')),
      memory: int.parse(m[3]!) * (win ? 1 : 1024),
      name: p.basename(m[4]!)
    ));
  }
  if (rows.isEmpty) throw Exception(tr('未取得进程数据', 'No process data'));
  return rows;
}

class Monitor extends StatefulWidget {
  const Monitor({super.key});
  @override
  State<Monitor> createState() => _MonitorState();
}

class _MonitorState extends State<Monitor> {
  final sampler = UsageSampler();
  Usage? usage;
  final trend = <(double, double)>[];
  List<Sample> rows = [];
  bool cpu = false, paused = false;
  String query = '', error = '';
  Timer? timer;
  bool sampling = false;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (sampling) return;
    sampling = true;
    try {
      Usage? current;
      try {
        if (sampler.previous == null) {
          await sampler.read();
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
        current = await sampler.read();
      } catch (_) {}
      final data = await sample();
      if (mounted && !paused) {
        setState(() {
          rows = data;
          usage = current;
          if (current?.cpu != null) {
            trend.add((current!.cpu!, current.used / current.total));
          }
          if (trend.length > 30) trend.removeAt(0);
          error = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
    sampling = false;
    if (mounted) {
      timer = Timer(const Duration(seconds: 3), () {
        if (!paused) refresh();
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Widget metric(bool flag) {
    final tint = flag ? const Color(0xff127f99) : teal;
    final first = rows.isEmpty
        ? null
        : rows.reduce(
            (a, b) => (flag ? a.cpu > b.cpu : a.memory > b.memory) ? a : b);
    final u = usage;
    final rate = flag
        ? u?.cpu
        : u == null
            ? null
            : u.used / u.total;
    final peak = first == null
        ? ''
        : flag
            ? '${first.cpu.toStringAsFixed(1)}%'
            : size(first.memory);
    final points = trend.map((pt) => flag ? pt.$1 : pt.$2).toList();
    return Expanded(
        child: Material(
            color: flag ? accentBg : accentBg,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                    color:
                        cpu == flag ? tint.withAlpha(145) : Colors.transparent,
                    width: 1.4)),
            child: InkWell(
                onTap: () => setState(() => cpu = flag),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: 14, horizontal: 18),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(flag ? Icons.speed : Icons.memory,
                                color: tint, size: 18),
                            SizedBox(width: 8),
                            Text(
                                flag
                                    ? tr('整机 CPU', 'System CPU')
                                    : u == null
                                        ? tr('物理内存', 'Physical memory')
                                        : tr(
                                            '内存   ${size(u.used)} / ${size(u.total)}',
                                            'Memory   ${size(u.used)} / ${size(u.total)}'),
                                style: TextStyle(
                                    color: tint,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13)),
                            const Spacer(),
                            if (cpu == flag)
                              Icon(Icons.arrow_downward, size: 16, color: tint)
                          ]),
                          SizedBox(height: 5),
                          Row(children: [
                            Text(
                                rate == null
                                    ? '—'
                                    : '${(rate * 100).toStringAsFixed(1)}%',
                                style: TextStyle(
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -.5)),
                            SizedBox(width: 18),
                            Expanded(
                                child: Tooltip(
                                    message: tr('最近 30 次整机占用率，纵轴 0–100%',
                                        'Last 30 samples, range 0–100%'),
                                    child: SizedBox(
                                        height: 32,
                                        child: CustomPaint(
                                            painter: Spark(points, tint)))))
                          ]),
                          SizedBox(height: 5),
                          LinearProgressIndicator(
                              value: rate ?? 0,
                              color: tint,
                              backgroundColor: tint.withAlpha(28),
                              borderRadius: BorderRadius.circular(4)),
                          SizedBox(height: 9),
                          Text(
                              first == null
                                  ? tr('读取中…', 'Loading…')
                                  : tr('最高  ·  $peak   ${first.name}',
                                      'Peak  ·  $peak   ${first.name}'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 13))
                        ])))));
  }

  @override
  Widget build(BuildContext context) {
    final shown = rows
        .where((e) =>
            e.name.toLowerCase().contains(query) ||
            e.pid.toString().contains(query))
        .toList()
      ..sort((a, b) =>
          cpu ? b.cpu.compareTo(a.cpu) : b.memory.compareTo(a.memory));
    return Column(children: [
      Row(children: [metric(false), SizedBox(width: 14), metric(true)]),
      SizedBox(height: 14),
      Row(children: [
        Text(tr('${shown.length} 个进程', '${shown.length} processes'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        SizedBox(width: 7),
        Tooltip(
            message: tr(
                '整机内存按系统计数估算。进程条形以列表最高值为基准。驻留内存可能共享，不能直接累加。每个逻辑核心最高约 100%。',
                'Estimated from system counters. Bars scale to the highest value. Resident memory can be shared, do not sum it. Each core supports up to 100%. '),
            child: Icon(Icons.info_outline, size: 16, color: muted)),
        const Spacer(),
        Text(paused ? tr('已暂停', 'Paused') : tr('约 3 秒刷新', 'Every 3 s'),
            style: TextStyle(color: muted, fontSize: 12)),
        IconButton(
            tooltip: paused ? tr('继续', 'Resume') : tr('暂停', 'Pause'),
            onPressed: () {
              setState(() => paused = !paused);
              if (!paused) {
                timer?.cancel();
                refresh();
              }
            },
            icon: Icon(
                paused ? Icons.play_circle_outline : Icons.pause_circle_outline,
                color: teal,
                size: 21)),
        SizedBox(width: 8),
        SizedBox(
            width: 190,
            height: 35,
            child: TextField(
                onChanged: (s) =>
                    setState(() => query = s.toLowerCase().trim()),
                style: TextStyle(fontSize: 13),
                decoration: InputDecoration(
                    isDense: true,
                    hintText: tr('搜索进程或 PID', 'Search process or  PID'),
                    prefixIcon: Icon(Icons.search, size: 17),
                    contentPadding: EdgeInsets.zero,
                    filled: true,
                    fillColor: soft,
                    border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.circular(10)))))
      ]),
      SizedBox(height: 10),
      Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
              color: soft, borderRadius: BorderRadius.circular(8)),
          child: DefaultTextStyle(
              style: TextStyle(fontSize: 12, color: muted),
              child: Row(children: [
                Expanded(child: Text(tr('进程名称', 'Process'))),
                SizedBox(width: 76, child: Text('PID')),
                for (final flag in [true, false])
                  SizedBox(
                      width: 111,
                      child: InkWell(
                          onTap: () => setState(() => cpu = flag),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(flag ? 'CPU' : tr('驻留内存', 'Memory'),
                                    style: TextStyle(
                                        color: cpu == flag ? teal : muted)),
                                if (cpu == flag)
                                  Icon(Icons.arrow_downward,
                                      size: 14, color: teal)
                              ])))
              ]))),
      if (error.isNotEmpty) Text(local(error)),
      Expanded(
          child: shown.isEmpty
              ? Center(
                  child: rows.isEmpty && error.isEmpty
                      ? const CircularProgressIndicator()
                      : Text(tr('未找到匹配进程', 'No matching processes')))
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final e = shown[i];
                    double strength = cpu
                        ? e.cpu / (shown.first.cpu == 0 ? 1 : shown.first.cpu)
                        : e.memory /
                            (shown.first.memory == 0 ? 1 : shown.first.memory);
                    final color = cpu ? const Color(0xff127f99) : teal;
                    return Container(
                        height: 50,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                            border: Border(
                                bottom: BorderSide(color: line, width: .7))),
                        child: Row(children: [
                          AppMark(e.pid, e.name),
                          SizedBox(width: 10),
                          Expanded(
                              child: Text(e.name,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontWeight: FontWeight.w500,
                                      fontSize: 13))),
                          SizedBox(width: 8),
                          SizedBox(
                              width: 76,
                              child: Text(e.pid.toString(),
                                  style:
                                      TextStyle(color: muted, fontSize: 12))),
                          for (final flag in [true, false])
                            SizedBox(
                                width: 111,
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                          flag
                                              ? '${e.cpu.toStringAsFixed(1)}%'
                                              : size(e.memory),
                                          style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: flag == cpu
                                                  ? FontWeight.w700
                                                  : FontWeight.normal,
                                              color:
                                                  flag == cpu ? color : ink)),
                                      if (flag == cpu) ...[
                                        SizedBox(height: 4),
                                        SizedBox(
                                            width: 75,
                                            child: LinearProgressIndicator(
                                                minHeight: 3,
                                                value: strength,
                                                color: color,
                                                backgroundColor: line,
                                                borderRadius:
                                                    BorderRadius.circular(3)))
                                      ]
                                    ]))
                        ]));
                  }))
    ]);
  }
}

class Spark extends CustomPainter {
  final List<double> values;
  final Color color;
  Spark(this.values, this.color);
  @override
  void paint(Canvas c, Size s) {
    if (values.isEmpty) return;

    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final point = Offset(s.width * (1 - (values.length - 1 - i) / 29),
          s.height - 3 - values[i] * (s.height - 6));
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
      if (i == values.length - 1) {
        c.drawCircle(point, 3, Paint()..color = color);
      }
    }
    c.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
    path.lineTo(s.width, s.height);
    path.lineTo(s.width * (1 - (values.length - 1) / 29), s.height);
    c.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [color.withAlpha(60), color.withAlpha(0)])
              .createShader(Offset.zero & s));
  }

  @override
  bool shouldRepaint(Spark old) => true;
}

class AppMark extends StatelessWidget {
  final int pid;
  final String name;
  const AppMark(this.pid, this.name, {super.key});
  static const channel = MethodChannel('diskwisp/icons');
  static final cache = <(int, String), Future<Uint8List?>>{};
  @override
  Widget build(BuildContext context) {
    final color = palette[name.hashCode % palette.length];
    final fallback = Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: color.withAlpha(24), borderRadius: BorderRadius.circular(7)),
        child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: TextStyle(
                color: color, fontWeight: FontWeight.bold, fontSize: 13)));
    if (!Platform.isMacOS) return fallback;
    if (cache.length > 1000) cache.clear();
    return FutureBuilder<Uint8List?>(
        key: ValueKey(pid),
        future: cache.putIfAbsent(
            (pid, name), () => channel.invokeMethod<Uint8List>('process', pid)),
        builder: (_, snap) => snap.hasData
            ? Image.memory(snap.data!, width: 28, height: 28)
            : fallback);
  }
}

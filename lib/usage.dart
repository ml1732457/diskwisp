import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

const systemChannel = MethodChannel('diskwisp/system');
typedef Usage = ({double? cpu, int used, int total});
List<int>? _windowsCounters() {
  final lib = DynamicLibrary.open('kernel32.dll');
  final times = lib.lookupFunction<
      Int32 Function(Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>),
      int Function(
          Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>)>('GetSystemTimes');
  final memory = lib.lookupFunction<Int32 Function(Pointer<Uint64>),
      int Function(Pointer<Uint64>)>('GlobalMemoryStatusEx');
  final ptr = calloc<Uint64>(11);
  try {
    ptr[3] = 64;
    if (times(ptr, ptr + 1, ptr + 2) == 0 || memory(ptr + 3) == 0) return null;
    return [ptr[1] + ptr[2], ptr[0], ptr[4] - ptr[5], ptr[4]];
  } finally {
    calloc.free(ptr);
  }
}

class UsageSampler {
  List<int>? previous;
  Future<Usage?> read() async {
    final next = Platform.isWindows
        ? _windowsCounters()
        : await systemChannel.invokeListMethod<int>('usage');
    if (next == null || next[3] <= 0) return null;
    final last = previous;
    previous = next;
    double? cpu;
    if (last != null && next[0] > last[0] && next[1] >= last[1]) {
      cpu = (1 - (next[1] - last[1]) / (next[0] - last[0])).clamp(0.0, 1.0);
    }
    return (cpu: cpu, used: next[2].clamp(0, next[3]), total: next[3]);
  }
}

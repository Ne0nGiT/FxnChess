import 'dart:convert';
import 'dart:io';
import 'uci_base.dart';

class _IoUci implements Uci {
  _IoUci(this._process)
      : lines = _process.stdout.transform(utf8.decoder).transform(const LineSplitter()) {
    _process.stderr.drain<void>();
  }
  final Process _process;
  @override
  final Stream<String> lines;
  @override
  void send(String command) => _process.stdin.writeln(command);
  @override
  void kill() => _process.kill();
}

String _find() {
  if (Platform.isAndroid) {
    // Binaries can only run from the native library folder; libflutter.so lives there.
    final maps = File('/proc/self/maps').readAsStringSync();
    final dir = RegExp(r'\s(/\S+)/libflutter\.so').firstMatch(maps)![1];
    return '$dir/libstockfish.so';
  }
  final name = Platform.isWindows ? 'stockfish.exe' : 'stockfish';
  final local = '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}$name';
  return File(local).existsSync() ? local : name;
}

Future<Uci> openUci(String? path) async => _IoUci(await Process.start(path ?? _find(), []));

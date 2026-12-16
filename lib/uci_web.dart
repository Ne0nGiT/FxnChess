import 'dart:async';
import 'dart:js_interop';
import 'uci_base.dart';

@JS('Worker')
extension type _Worker._(JSObject _) implements JSObject {
  external _Worker(String url);
  external void postMessage(String message);
  external void terminate();
  external set onmessage(JSFunction handler);
}

extension type _Message._(JSObject _) implements JSObject {
  external JSAny? get data;
}

/// Stockfish.js (WebAssembly) runs in a worker; CI copies it to web/stockfish/.
class _WebUci implements Uci {
  _WebUci(this._worker) {
    _worker.onmessage = ((_Message e) {
      final data = e.data;
      if (data.isA<JSString>()) _out.add((data as JSString).toDart);
    }).toJS;
  }
  final _Worker _worker;
  final _out = StreamController<String>.broadcast();
  @override
  Stream<String> get lines => _out.stream;
  @override
  void send(String command) => _worker.postMessage(command);
  @override
  void kill() => _worker.terminate();
}

Future<Uci> openUci(String? path) async => _WebUci(_Worker('stockfish/sf.js'));

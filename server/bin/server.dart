import 'dart:io';
import '../../lib/server_core.dart';

Future<void> main() async {
  final secret = Platform.environment['SECRET'] ?? '';
  if (secret.length < 16) {
    stderr.writeln('Set SECRET (16+ characters)');
    exit(1);
  }
  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  await GameServer(secret).serve(port);
  stdout.writeln('FxnChess server on :$port');
}

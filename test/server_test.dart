import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:fxnchess/server_core.dart';

typedef Client = ({WebSocket socket, List<Map<String, dynamic>> inbox});

Future<Map<String, dynamic>> next(Client c, String type) async {
  while (true) {
    final i = c.inbox.indexWhere((m) => m['t'] == type);
    if (i >= 0) return c.inbox.removeAt(i);
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test('server validates moves and rates the match', () async {
    final server = GameServer('0123456789abcdef', soundGap: Duration.zero);
    final http = await server.serve(0);
    Future<Client> join(String name) async {
      final socket = await WebSocket.connect('ws://127.0.0.1:${http.port}');
      final inbox = <Map<String, dynamic>>[];
      socket.listen((d) => inbox.add(jsonDecode(d as String)));
      socket.add(jsonEncode({'t': 'hello', 'name': name}));
      socket.add(jsonEncode({'t': 'queue', 'base': 180, 'inc': 0}));
      return (socket: socket, inbox: inbox);
    }

    final a = await join('a'), b = await join('b');
    final startA = await next(a, 'start');
    await next(b, 'start');
    final white = startA['white'] == true ? a : b, black = white == a ? b : a;
    for (var i = 1; i <= 6; i++) {
      white.socket.add(jsonEncode({'t': 'sound', 'id': 'meme_$i'}));
    }
    for (var i = 1; i <= 5; i++) {
      expect((await next(black, 'sound'))['id'], 'meme_$i');
    }
    expect((await next(white, 'error'))['message'], contains('5'));
    black.socket.add(jsonEncode({'t': 'move', 'm': 'e7e5'})); // not Black's turn
    const moves = ['f2f3', 'e7e5', 'g2g4', 'd8h4'];
    for (var i = 0; i < moves.length; i++) {
      (i.isEven ? white : black).socket.add(jsonEncode({'t': 'move', 'm': moves[i]}));
      expect((await next(white, 'state'))['moves'], moves.sublist(0, i + 1));
    }
    final over = await next(white, 'over');
    expect(over['result'], 'Đen thắng: chiếu hết');
    expect(over['delta'], -20);
    expect(over['vfx'], 'v_launch');
    expect(black.inbox.where((m) => m['t'] == 'sound'), isEmpty); // the 6th was refused
    expect((await next(black, 'over'))['elo'], 1220);
    await a.socket.close();
    await b.socket.close();
    await server.close();
  });
}

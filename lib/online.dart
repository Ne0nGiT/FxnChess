import 'dart:convert';
import 'dart:io';

typedef RemoteGame = ({String title, String date, String pgn});
const _limit = 20;

Future<String> _get(Uri url, String accept) async {
  final client = HttpClient()
    ..userAgent = 'FxnChess'
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(url);
    request.headers.set('Accept', accept);
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode == 404) throw 'Không tìm thấy người chơi';
    if (response.statusCode == 429) throw 'Bị giới hạn, thử lại sau 1 phút';
    if (response.statusCode != 200) throw 'Lỗi máy chủ ${response.statusCode}';
    return await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 30));
  } finally {
    client.close(force: true);
  }
}

String _day(int ms) => DateTime.fromMillisecondsSinceEpoch(ms).toString().substring(0, 10);

/// One monthly archive, newest game first. Variants are skipped.
List<RemoteGame> parseChessCom(String body) => [
      for (final g in (jsonDecode(body)['games'] as List).reversed)
        if (g['rules'] == 'chess' && g['pgn'] != null)
          (
            title: '${g['white']['username']} (${g['white']['rating']}) '
                '${g['white']['result'] == 'win' ? '1-0' : g['black']['result'] == 'win' ? '0-1' : '½-½'} '
                '${g['black']['username']} (${g['black']['rating']})',
            date: '${_day(g['end_time'] * 1000)} · ${g['time_class']}',
            pgn: g['pgn'] as String,
          )
    ];

List<RemoteGame> parseLichess(String body) {
  String name(Map<String, dynamic> p) => p['user'] != null
      ? '${p['user']['name']} (${p['rating'] ?? '?'})'
      : 'Máy ${p['aiLevel'] ?? '?'}';
  return [
    for (final line in const LineSplitter().convert(body))
      if (line.trim().isNotEmpty)
        if (jsonDecode(line) case final Map<String, dynamic> g
            when (g['variant'] == 'standard' || g['variant'] == 'fromPosition') && g['pgn'] != null)
          (
            title: '${name(g['players']['white'])} '
                '${g['winner'] == 'white' ? '1-0' : g['winner'] == 'black' ? '0-1' : '½-½'} '
                '${name(g['players']['black'])}',
            date: '${_day(g['createdAt'])} · ${g['speed']}',
            pgn: g['pgn'] as String,
          )
  ];
}

Future<String?> fetchAvatar(String user) async {
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(user)) return null;
  try {
    final url = Uri.parse('https://api.chess.com/pub/player/${user.toLowerCase()}');
    return jsonDecode(await _get(url, 'application/json'))['avatar'] as String?;
  } catch (_) {
    return null;
  }
}

Future<List<RemoteGame>> fetchGames(bool lichess, String user) async {
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(user)) throw 'Tên không hợp lệ';
  if (lichess) {
    final url = Uri.parse('https://lichess.org/api/games/user/$user?max=$_limit&pgnInJson=true');
    return parseLichess(await _get(url, 'application/x-ndjson'));
  }
  final base = 'https://api.chess.com/pub/player/${user.toLowerCase()}/games';
  final list = await _get(Uri.parse('$base/archives'), 'application/json');
  final games = <RemoteGame>[];
  // Newest months first, one request at a time.
  for (final month in (jsonDecode(list)['archives'] as List).reversed.take(3)) {
    games.addAll(parseChessCom(await _get(Uri.parse(month), 'application/json')));
    if (games.length >= _limit) break;
  }
  return games.take(_limit).toList();
}

/// 20 random puzzles from the Lichess puzzle database (CC0).
Future<List<Map<String, dynamic>>> fetchPuzzleBatch() async {
  final body = await _get(Uri.parse('https://lichess.org/api/puzzle/batch/mix?nb=20'), 'application/json');
  return List<Map<String, dynamic>>.from(jsonDecode(body)['puzzles']);
}

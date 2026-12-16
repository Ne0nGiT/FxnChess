import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

class Profile {
  Profile(this.name, {this.elo = 1200, this.win = 0, this.draw = 0, this.loss = 0, List<int>? history})
      : history = history ?? [elo];
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(j['name'],
      elo: j['elo'],
      win: j['win'],
      draw: j['draw'],
      loss: j['loss'],
      history: List<int>.from(j['history']));
  final String name;
  int elo, win, draw, loss;
  final List<int> history;

  /// score: 1 win, .5 draw, 0 loss. Returns the rating change.
  int record(int opponent, double score) {
    final k = win + draw + loss < 30 ? 40 : (elo < 2400 ? 20 : 10);
    final expected = 1 / (1 + pow(10, (opponent - elo) / 400));
    final before = elo;
    elo = max(100, elo + (k * (score - expected)).round());
    score == 1 ? win++ : (score == 0 ? loss++ : draw++);
    history.add(elo);
    if (history.length > 100) history.removeAt(0);
    return elo - before;
  }

  Map<String, dynamic> toJson() =>
      {'name': name, 'elo': elo, 'win': win, 'draw': draw, 'loss': loss, 'history': history};
}

/// Without load() everything stays in memory (used by tests).
class Store {
  SharedPreferences? _prefs;
  List<Profile> profiles = [Profile('Người chơi')];
  int active = 0, theme = 0;
  bool sound = true;
  List<Map<String, dynamic>> games = [];
  Map<String, dynamic>? current;
  Map<String, String> users = {};
  int coins = 0, puzzleRating = 1200, puzzleSolved = 0;
  List<Map<String, dynamic>> puzzles = [];
  List<String> done = [];
  Set<String> owned = {};
  String board = 'b_slate', pieces = 'p_basic';

  static const maxLoadout = 10;
  String vfx = 'v_launch';
  List<String> loadout = ['sac_rook', 'sac_queen_org', 'sac_queen_new'];

  /// False when the soundboard is already full.
  bool toggleSound(String id) {
    if (loadout.remove(id)) return true;
    if (loadout.length >= maxLoadout) return false;
    loadout.add(id);
    return true;
  }

  bool buy(String id, int price) {
    if (price == 0 || owned.contains(id)) return true;
    if (coins < price) return false;
    coins -= price;
    owned.add(id);
    return true;
  }
  Profile get profile => profiles[active];
  bool get persistent => _prefs != null;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString('fxn');
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      profiles = [for (final p in j['profiles']) Profile.fromJson(p)];
      active = j['active'];
      theme = j['theme'];
      sound = j['sound'];
      games = List<Map<String, dynamic>>.from(j['games']);
      current = j['current'];
      users = Map<String, String>.from(j['users'] ?? {});
      coins = j['coins'] ?? 0;
      if (coins > 100000) coins = 0; // drop the old unlimited dev coins
      puzzleRating = j['pr'] ?? 1200;
      puzzleSolved = j['ps'] ?? 0;
      puzzles = List<Map<String, dynamic>>.from(j['puzzles'] ?? []);
      done = List<String>.from(j['done'] ?? []);
      owned = Set<String>.from(j['owned'] ?? []);
      board = j['board'] ?? board;
      pieces = j['pieces'] ?? pieces;
      vfx = j['vfx'] ?? vfx;
      loadout = List<String>.from(j['loadout'] ?? loadout);
    } catch (_) {
      await _prefs!.setString('fxn_backup', raw); // keep unreadable data
    }
  }

  void addGame(String title, String pgn, bool rated) {
    final date = DateTime.now().toString().substring(0, 16);
    games.insert(0, {'title': title, 'date': date, 'pgn': pgn, 'rated': rated});
    if (games.length > 50) games.removeLast();
    current = null;
    save();
  }

  void save() => _prefs?.setString(
      'fxn',
      jsonEncode({
        'profiles': profiles,
        'active': active,
        'theme': theme,
        'sound': sound,
        'games': games,
        'current': current,
        'users': users,
        'coins': coins,
        'pr': puzzleRating,
        'ps': puzzleSolved,
        'puzzles': puzzles,
        'done': done,
        'owned': owned.toList(),
        'board': board,
        'pieces': pieces,
        'vfx': vfx,
        'loadout': loadout,
      }));
}

final store = Store();

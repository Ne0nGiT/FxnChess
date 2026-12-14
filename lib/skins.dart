import 'package:flutter/material.dart';
import 'chess.dart';
import 'store.dart';

const glyph = {'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'};

typedef BoardTheme = ({String id, String name, int price, int light, int dark});
typedef PieceSet = ({
  String id, String name, int price, int white, int black, int whiteEdge, int blackEdge, String font
});

const boardThemes = <BoardTheme>[
  (id: 'b_slate', name: 'Xanh xám', price: 0, light: 0xFFDEE3E6, dark: 0xFF7B98A8),
  (id: 'b_green', name: 'Giải đấu', price: 500, light: 0xFFEEEED2, dark: 0xFF769656),
  (id: 'b_wood', name: 'Gỗ', price: 1000, light: 0xFFF0D9B5, dark: 0xFFB58863),
  (id: 'b_violet', name: 'Tím', price: 1500, light: 0xFFE6E0F3, dark: 0xFF8877B7),
  (id: 'b_night', name: 'Đêm', price: 2000, light: 0xFF8D99AE, dark: 0xFF3D4660),
  (id: 'b_candy', name: 'Kẹo', price: 2500, light: 0xFFFFE4EC, dark: 0xFFE58CA8),
];

const pieceSets = <PieceSet>[
  (id: 'p_basic', name: 'Cơ bản', price: 0, white: 0xFFFFFFFF, black: 0xFF17191C, whiteEdge: 0xFF000000, blackEdge: 0x8AFFFFFF, font: 'Pieces'),
  (id: 'p_classic', name: 'Cổ điển', price: 1000, white: 0xFFFFFFFF, black: 0xFF17191C, whiteEdge: 0xFF000000, blackEdge: 0x8AFFFFFF, font: 'Serif'),
  (id: 'p_gold', name: 'Vàng & mun', price: 3000, white: 0xFFFFD54F, black: 0xFF2B1B12, whiteEdge: 0xFF5D4300, blackEdge: 0xFFFFD54F, font: 'Serif'),
  (id: 'p_neon', name: 'Neon', price: 5000, white: 0xFF4DF3FF, black: 0xFFFF3DBB, whiteEdge: 0xFF003A40, blackEdge: 0xFF3A0028, font: 'Pieces'),
  (id: 'p_ice', name: 'Băng & lửa', price: 8000, white: 0xFFCDEBFF, black: 0xFF9B1C1C, whiteEdge: 0xFF1565C0, blackEdge: 0xFFFF9800, font: 'Pieces'),
];

BoardTheme get boardTheme =>
    boardThemes.firstWhere((t) => t.id == store.board, orElse: () => boardThemes.first);
PieceSet get pieceSet =>
    pieceSets.firstWhere((t) => t.id == store.pieces, orElse: () => pieceSets.first);

Widget pieceText(String p, double size, [PieceSet? set]) {
  final s = set ?? pieceSet, white = isWhite(p);
  return Text(
    '${glyph[p.toLowerCase()]}\uFE0E',
    style: TextStyle(
      fontFamily: s.font,
      fontSize: size,
      height: 1,
      color: Color(white ? s.white : s.black),
      shadows: [Shadow(blurRadius: 2, color: Color(white ? s.whiteEdge : s.blackEdge))],
    ),
  );
}

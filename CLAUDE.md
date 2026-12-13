# FXNCHESS — MASTER ROADMAP & EXECUTION PROTOCOL

## 1. Project Overview & Tech Stack
- **Project:** FxnChess (Cross-platform chess app for Android `.apk`, Windows `.exe`, Linux `.deb`).
- **Stack:** Flutter (Dart) with Material Design 3, FIDE-compliant chess engine, smooth animations, optimized for low-end mobile devices.
- **Pre-check:** Inspect workspace, read `CLAUDE.md`/docs if available, and reuse existing architecture.

## 2. Strict Execution & Token-Efficiency Rules
- **ONE PHASE AT A TIME:** Implement ONLY the currently active phase. NEVER start or implement the next phase automatically.
- **STOP & WAIT:** After completing, testing, and reporting the current phase, **STOP** and wait for my explicit approval (e.g., "Approve Phase X, start Phase Y") before proceeding.
- **TOKEN EFFICIENCY:**
  - Keep explanations, summaries, and reports ultra-concise (bullet points only, no fluff).
  - Do NOT print entire unchanged files; output only modified/created code or concise diffs.
  - Keep code modular, clean, and free of bloated comments.
- **CODE SAFETY:** Preserve ALL existing working features, avoid breaking unrelated systems, keep desktop/mobile responsive, and avoid unnecessary dependencies.

## 3. Master Development Roadmap (12 Phases)

- **#00001 — Phase 1: Core Setup & Pass-and-Play**
  - Flutter MD3 shell (responsive mobile/desktop, light/dark theme).
  - Interactive chessboard (drag-and-drop & tap-to-move, smooth slide animations, legal/last-move highlights).
  - Full FIDE rules (castling, en passant, promotion dialog, check/checkmate, stalemate, 3-fold repetition, 50-move, insufficient material).
  - Controls: New Game, Flip Board, Undo Move, Game Over dialog.

- **#00002 — Phase 2: Clocks, Premoves, Basic SFX & PGN/FEN**
  - FIDE time controls (Bullet, Blitz, Rapid, Classical + increments) with active countdown clocks.
  - Chess.com-style Premove queue (visual highlight + auto-execute on opponent move, cancel on right-click/tap).
  - Basic move/capture/check/castle/game-end SFX.
  - Import/Export PGN and FEN strings.

- **#00003 — Phase 3: Stockfish Offline AI**
  - Integrate Stockfish engine offline (cross-platform compatible).
  - Bot difficulty levels mapped to Elo ratings (e.g., 400 to 3000+ Elo) with realistic move delays.

- **#00004 — Phase 4: Elo System & Local Storage**
  - Standard Elo rating calculation for player vs. Bots and player profiles.
  - Local persistence (SharedPreferences/Hive/SQLite) for user stats, Elo history, saved games, and settings.

- **#00005 — Phase 5: Game Review & Evaluation Bar**
  - Real-time & post-game Eval Bar powered by Stockfish.
  - Move classification system: Brilliant (`!!`), Great (`!`), Best, Excellent, Good, Inaccuracy (`?!`), Mistake (`?`), Blunder (`??`), and Miss.
  - Move-by-move review navigation with accuracy percentage.

- **#00006 — Phase 6: Chess.com & Lichess API Import**
  - Fetch public player game archives via Chess.com and Lichess REST APIs by username.
  - Load imported games into the board viewer and Phase 5 Game Review analyzer.

- **#00007 — Phase 7: Economy (Infinite Dev Coins) & Cosmetic Shop**
  - In-game currency system initialized with infinite coins (`999,999,999`) for development/testing.
  - Shop UI to browse, buy, and equip custom Piece Sets (skins) and Board Themes (skins).

- **#00008 — Phase 8: Meme Soundboard (Offline/Bot)**
  - Add Meme Sound packs to the Shop (e.g., GothamChess *"AND I SACRIFICE, THE ROOK!"*, viral chess memes).
  - Loadout manager: Equip up to **10 meme sounds** for Offline & Bot matches.
  - In-game collapsible Soundboard panel to trigger audio clips mid-match.
  - I will send you more meme sound when you get to this phase, remind me

- **#00009 — Phase 9: TikTok-Style Checkmate Animations**
  - Add Checkmate VFX bundles to the Shop.
  - Implement dramatic, GPU-friendly checkmate animations (e.g., checkmating piece enlarges, launches into space, slams down onto the enemy King, knocking the King backward off the board).

- **#00010 — Phase 10: Online Multiplayer & Server Authority**
  - Online matchmaking (by time control & Elo) and private room codes.
  - Real-time move/clock synchronization with server-side move validation and anti-cheat authority.
  - Online Elo updates post-match.

- **#00011 — Phase 11: Online Soundboard & Checkmate Sync**
  - Enforce **5 meme sound slots** limit for Online matches and sync triggered soundboard audio to opponent.
  - Sync equipped Checkmate VFX so both players see the winner's animation.

- **#00012 — Phase 12: Low-End Optimization & Multi-Platform Packaging**
  - Profile and optimize frame times, memory, and asset loading for low-end Android devices.
  - Configure build scripts/manifests for Android (`.apk`), Windows (`.exe`), and Linux (`.deb`).

## 4. Current Instruction
**START WITH `#00001 — Phase 1` ONLY.**
After finishing Phase 1:
1. Test all FIDE rules and UI responsiveness.
2. Fix any issues found.
3. Briefly list modified/created files and test results.
4. **STOP** and wait for my approval before touching Phase 2.

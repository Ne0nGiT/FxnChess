/// A running UCI chess engine: a child process on native, a Web Worker in the browser.
abstract class Uci {
  Stream<String> get lines;
  void send(String command);
  void kill();
}

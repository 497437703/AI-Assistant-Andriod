import 'package:flutter/foundation.dart';

/// Tells the open conversation that the wake word was just heard.
///
/// Kept separate from the spotter so the chat screen does not load native code.
class WakeBus extends ChangeNotifier {
  bool pending = false;
  bool engineReady = false;
  String phrase = '小智';

  void requestListen() {
    pending = true;
    notifyListeners();
  }

  /// Returns true once per [requestListen].
  bool takePending() {
    if (!pending) return false;
    pending = false;
    return true;
  }

  void update({required bool engineReady, required String phrase}) {
    this.engineReady = engineReady;
    this.phrase = phrase;
    notifyListeners();
  }
}

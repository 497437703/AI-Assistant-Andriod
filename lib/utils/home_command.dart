enum HomeDeviceKind { light, cover }

enum HomeDeviceAction { turnOn, turnOff }

class HomeCommand {
  const HomeCommand({
    required this.kind,
    required this.action,
    this.name,
  });

  final HomeDeviceKind kind;
  final HomeDeviceAction action;

  /// Spoken device name, if the phrase named one. Null means every device
  /// of this kind.
  final String? name;
}

/// Short spoken commands only. A longer sentence that merely mentions a
/// light or curtain is left for the conversation.
HomeCommand? parseHomeCommand(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'[。！？!?，,、\s]'), '');
  text = text.replaceFirst(RegExp(r'^(请|帮我|给我|麻烦)'), '');
  text = text.replaceFirst(RegExp(r'^把'), '');
  if (text.isEmpty || text.length > 16) return null;

  final verbFirst = RegExp(
    r'^(打开|拉开|关闭|关上|拉上|关掉|开|关)(一下)?(所有|全部)?(.+?)?(灯|灯光|电灯|窗帘|帘子)$',
  ).firstMatch(text);
  if (verbFirst != null) {
    return _command(
      verb: verbFirst.group(1)!,
      all: verbFirst.group(3),
      name: verbFirst.group(4),
      noun: verbFirst.group(5)!,
    );
  }

  final nounFirst = RegExp(
    r'^(所有|全部)?(.+?)?(灯|灯光|电灯|窗帘|帘子)(打开|拉开|关闭|关上|拉上|关掉|开|关)$',
  ).firstMatch(text);
  if (nounFirst != null) {
    return _command(
      verb: nounFirst.group(4)!,
      all: nounFirst.group(1),
      name: nounFirst.group(2),
      noun: nounFirst.group(3)!,
    );
  }
  return null;
}

HomeCommand _command({
  required String verb,
  required String? all,
  required String? name,
  required String noun,
}) {
  var spoken = name;
  if (spoken == '的' || spoken == '一下') spoken = null;
  if (spoken != null && spoken.startsWith('的')) {
    spoken = spoken.substring(1);
  }
  if (spoken != null && spoken.endsWith('的')) {
    spoken = spoken.substring(0, spoken.length - 1);
  }
  if (spoken != null && spoken.isEmpty) spoken = null;
  if (all != null) spoken = null;
  final on = verb == '打开' || verb == '拉开' || verb == '开';
  return HomeCommand(
    kind:
        noun.startsWith('灯') ? HomeDeviceKind.light : HomeDeviceKind.cover,
    action: on ? HomeDeviceAction.turnOn : HomeDeviceAction.turnOff,
    name: spoken,
  );
}

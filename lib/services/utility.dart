// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
String getTimestamp() {
  final now = DateTime.now();
  final h = now.hour.toString().padLeft(2, '0');
  final m = now.minute.toString().padLeft(2, '0');
  final s = now.second.toString().padLeft(2, '0');
  final ms = now.millisecond.toString().padLeft(3, '0');
  return '[$h:$m:$s.$ms]';
}

String logHeader(String caller) {
  return "[$caller]${getTimestamp()}";
}

void wait(msTime) async {
  await Future.delayed(Duration(milliseconds: msTime), () {});
}

String displayName(String name) {
  final int hyphenIndex = name.indexOf('-');
  if (hyphenIndex != -1) {
    return name.substring(0, hyphenIndex);
  }
  return name;
}

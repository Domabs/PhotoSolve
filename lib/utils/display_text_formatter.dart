/// API에서 받아온 풀이 깔끔하게 정리함
class DisplayTextFormatter {
  const DisplayTextFormatter._();

  static String format(String value) {

    var text = value
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u00a0', ' ')
        .replaceAll(
          RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'),
          '',
        )
        .replaceAll(RegExp(r'[\u200B\uFEFF]'), '');

    final lines = text.split('\n');
    final cleanedLines = <String>[];
    for (final line in lines) {
      final cleaned = line.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
      if (cleaned.isEmpty) {
        if (cleanedLines.isNotEmpty && cleanedLines.last.isNotEmpty) {
          cleanedLines.add('');
        }
      } else {
        cleanedLines.add(cleaned);
      }
    }
    return cleanedLines.join('\n').trim();
  }
}

/// Cleans text for display without changing the original sent to the API.
class DisplayTextFormatter {
  const DisplayTextFormatter._();

  static String format(String value) {
    var text = value;
    // Some OCR/API responses arrive with JSON escapes applied more than once.
    for (var pass = 0; pass < 3; pass++) {
      final decoded = _decodeEscapes(text);
      if (decoded == text) break;
      text = decoded;
    }

    text = text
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

  static String _decodeEscapes(String value) {
    final output = StringBuffer();
    for (var index = 0; index < value.length; index++) {
      final current = value[index];
      if (current != r'\' || index + 1 >= value.length) {
        output.write(current);
        continue;
      }

      final next = value[index + 1];
      switch (next) {
        case 'n':
        case 'r':
        case 'f':
        case 'v':
          output.write('\n');
          index++;
        case 't':
          output.write(' ');
          index++;
        case 'b':
          index++;
        case r'\':
        case '"':
        case "'":
        case '/':
          output.write(next);
          index++;
        case 'u':
          if (index + 5 < value.length) {
            final codeUnit = int.tryParse(
              value.substring(index + 2, index + 6),
              radix: 16,
            );
            if (codeUnit != null) {
              output.writeCharCode(codeUnit);
              index += 5;
              break;
            }
          }
          output.write(current);
        default:
          output.write(current);
      }
    }
    return output.toString();
  }
}

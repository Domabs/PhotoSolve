import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// LaTeX 명령 flutter_math 패키지가 받아서 처리함
class MathText extends StatelessWidget {
  const MathText({
    super.key,
    required this.text,
    required this.style,
    this.maxLines,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;

  static final _displayMath = RegExp(r'\\\[(.*?)\\\]', dotAll: true);
  static final _inlineMath = RegExp(r'\\\((.*?)\\\)', dotAll: true);

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    var cursor = 0;

    for (final match in _displayMath.allMatches(text)) {
      if (match.start > cursor) {
        children.add(_inlineText(text.substring(cursor, match.start)));
      }

      final formula = match.group(1)?.trim() ?? '';
      if (formula.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Math.tex(
                formula,
                mathStyle: MathStyle.display,
                textStyle: style,
                onErrorFallback: (_) =>
                    SelectableText(r'\[' + formula + r'\]', style: style),
              ),
            ),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < text.length) {
      children.add(_inlineText(text.substring(cursor)));
    }
    if (children.isEmpty) children.add(_inlineText(text));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _inlineText(String value) {
    if (value.isEmpty) return const SizedBox.shrink();

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _inlineMath.allMatches(value)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: value.substring(cursor, match.start)));
      }
      final formula = match.group(1)?.trim() ?? '';
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Math.tex(
              formula,
              mathStyle: MathStyle.text,
              textStyle: style,
              onErrorFallback: (_) => Text(match.group(0) ?? '', style: style),
            ),
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < value.length) {
      spans.add(TextSpan(text: value.substring(cursor)));
    }

    return SelectableText.rich(
      TextSpan(style: style, children: spans),
      style: style,
      maxLines: maxLines,
    );
  }
}

import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utils/display_text_formatter.dart';
import 'math_text.dart';

class ResultCard extends StatelessWidget {
  const ResultCard({
    super.key,
    required this.title,
    required this.icon,
    required this.content,
  });

  final String title;
  final String content;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.green, size: 20),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        MathText(
          text: DisplayTextFormatter.format(content),
          style: const TextStyle(
            color: Color(0xFF3F4D46),
            height: 1.7,
            fontSize: 15,
          ),
        ),
      ],
    ),
  );
}

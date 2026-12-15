import 'dart:io' as io;

import 'package:flutter/material.dart';

import '../services/solve_service.dart';
import '../theme/app_colors.dart';
import 'solution_screen.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.imagePath,
    required this.mimeType,
    this.onQuestionSaved,
  });

  final String imagePath;
  final String mimeType;
  final VoidCallback? onQuestionSaved;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _promptController = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _solve() async {
    setState(() => _loading = true);
    try {
      final solution = await SolveService().solveImage(
        imagePath: widget.imagePath,
        mimeType: widget.mimeType,
        prompt: _promptController.text.trim(),
      );
      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SolutionScreen(
            imagePath: widget.imagePath,
            mimeType: widget.mimeType,
            solution: solution,
            onQuestionSaved: widget.onQuestionSaved,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('사진 확인', style: TextStyle(fontWeight: FontWeight.w700)),
      backgroundColor: AppColors.paper,
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.file(
              io.File(widget.imagePath),
              height: 320,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const SizedBox(
                height: 240,
                child: Center(child: Text('사진을 표시할 수 없어요.')),
              ),
            ),
          ),

          const SizedBox(height: 9),
          const Text(
            '요청 사항을 입력해주세요',
            style: TextStyle(
              fontSize: 21,
              color: AppColors.ink,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 18),
          TextField(
            controller: _promptController,
            enabled: !_loading,
            minLines: 2,
            maxLines: 4,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: '요청 사항',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: _loading ? null : _solve,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(
                _loading ? '사진을 살펴보는 중…' : '이미지로 풀이하기',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

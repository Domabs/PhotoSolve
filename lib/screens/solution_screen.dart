import 'dart:io' as io;

import 'package:flutter/material.dart';

import '../models/question_category.dart';
import '../services/question_service.dart';
import '../theme/app_colors.dart';
import '../widgets/category_name_dialog.dart';
import '../widgets/result_card.dart';

class SolutionScreen extends StatefulWidget {
  const SolutionScreen({
    super.key,
    required this.imagePath,
    required this.mimeType,
    required this.solution,
    this.onQuestionSaved,
  });

  final String imagePath;
  final String mimeType;
  final String solution;
  final VoidCallback? onQuestionSaved;

  @override
  State<SolutionScreen> createState() => _SolutionScreenState();
}

class _SolutionScreenState extends State<SolutionScreen> {
  final _questions = QuestionService();
  final _keywordsController = TextEditingController();
  List<QuestionCategory> _categories = [];
  int? _categoryId;
  bool _loadingCategories = true;
  bool _saving = false;
  String? _categoryError;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _keywordsController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _questions.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _loadingCategories = false;
        _categoryError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingCategories = false;
        _categoryError = '카테고리를 불러오지 못했어요. 서버 연결을 확인해 주세요.';
      });
    }
  }

  Future<void> _addCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const CategoryNameDialog(),
    );
    if (name == null || name.isEmpty) return;

    try {
      final category = await _questions.createCategory(name);
      if (!mounted) return;
      setState(() {
        _categories = [..._categories, category];
        _categoryId = category.id;
        _categoryError = null;
      });
    } catch (error) {
      if (!mounted) return;
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _save() async {
    final categoryId = _categoryId;
    if (categoryId == null) {
      _showMessage('카테고리를 선택해 주세요.');
      return;
    }
    setState(() => _saving = true);
    try {
      await _questions.createQuestion(
        imagePath: widget.imagePath,
        mimeType: widget.mimeType,
        explanation: widget.solution,
        keywords: _keywordsController.text,
        categoryId: categoryId,
      );
      if (!mounted) return;
      final onSaved = widget.onQuestionSaved;
      Navigator.of(context).popUntil((route) => route.isFirst);
      onSaved?.call();
    } catch (error) {
      if (!mounted) return;
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('풀이 결과', style: TextStyle(fontWeight: FontWeight.w700)),
      backgroundColor: AppColors.paper,
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFE4EFE8),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_rounded, color: AppColors.green, size: 26),
                SizedBox(height: 12),
                Text(
                  '풀이를 확인해 주세요',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 21,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  '문제와 풀이를 확인해 보세요.',
                  style: TextStyle(color: Color(0xFF52635B)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '문제 사진',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    io.File(widget.imagePath),
                    width: double.infinity,
                    height: 220,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ResultCard(
            title: '풀이',
            icon: Icons.auto_awesome_rounded,
            content: widget.solution,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _keywordsController,
            maxLength: 500,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: '검색 키워드',
              hintText: '예: 방정식, 근의 공식',
              helperText: '쉼표로 구분해 입력하면 문제 목록에서 찾을 수 있어요.',
              prefixIcon: Icon(Icons.sell_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _loadingCategories
                    ? const LinearProgressIndicator()
                    : DropdownButtonFormField<int>(
                        initialValue: _categoryId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: '카테고리',
                          border: OutlineInputBorder(),
                        ),
                        hint: const Text('저장할 카테고리 선택'),
                        items: _categories
                            .map(
                              (category) => DropdownMenuItem<int>(
                                value: category.id,
                                child: Text(category.name),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setState(() => _categoryId = value),
                      ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: '카테고리 추가',
                onPressed: _loadingCategories ? null : _addCategory,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (_categoryError != null) ...[
            const SizedBox(height: 8),
            Text(
              _categoryError!,
              style: const TextStyle(color: Colors.redAccent),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _saving || _categoryId == null ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.bookmark_add_outlined),
              label: Text(_saving ? '저장 중…' : '카테고리에 저장'),
            ),
          ),
        ],
      ),
    ),
  );
}

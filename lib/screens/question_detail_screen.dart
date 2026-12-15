import 'package:flutter/material.dart';

import '../models/question_category.dart';
import '../models/saved_question.dart';
import '../services/question_service.dart';
import '../theme/app_colors.dart';
import '../utils/display_text_formatter.dart';
import '../widgets/math_text.dart';

class QuestionDetailScreen extends StatefulWidget {
  const QuestionDetailScreen({super.key, required this.question});

  final SavedQuestion question;

  @override
  State<QuestionDetailScreen> createState() => _QuestionDetailScreenState();
}

class _QuestionDetailScreenState extends State<QuestionDetailScreen> {
  final _service = QuestionService();
  late final _explanationController = TextEditingController(
    text: widget.question.explanation,
  );
  late final _keywordsController = TextEditingController(
    text: widget.question.keywords,
  );
  List<QuestionCategory> _categories = [];
  int? _categoryId;
  bool _loading = true;
  bool _saving = false;
  bool _editingExplanation = false;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.question.categoryId;
    _loadCategories();
  }

  @override
  void dispose() {
    _explanationController.dispose();
    _keywordsController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _service.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        if (_categoryId != null &&
            !categories.any((category) => category.id == _categoryId)) {
          _categoryId = null;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showError(error);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _service.updateQuestion(
        id: widget.question.id,
        categoryId: _categoryId,
        explanation: _explanationController.text,
        keywords: _keywordsController.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('문제 삭제'),
        content: const Text('이 문제 사진과 풀이를 삭제할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _service.deleteQuestion(widget.question.id);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('문제 상세'),
      backgroundColor: AppColors.paper,
      actions: [
        IconButton(
          tooltip: '삭제',
          onPressed: _saving ? null : _delete,
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.network(
              _service.imageUri(widget.question.imagePath).toString(),
              height: 280,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox(
                height: 220,
                child: Center(
                  child: Icon(Icons.broken_image_outlined, size: 42),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '풀이',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              TextButton.icon(
                onPressed: _saving
                    ? null
                    : () => setState(
                        () => _editingExplanation = !_editingExplanation,
                      ),
                icon: Icon(
                  _editingExplanation ? Icons.visibility_outlined : Icons.edit,
                ),
                label: Text(_editingExplanation ? '미리보기' : '풀이 수정'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_editingExplanation)
            TextField(
              controller: _explanationController,
              minLines: 8,
              maxLines: 18,
              enabled: !_saving,
              textAlignVertical: TextAlignVertical.top,
              decoration: InputDecoration(
                hintText: '풀이 내용을 수정해 주세요.',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(18),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: MathText(
                text: DisplayTextFormatter.format(_explanationController.text),
                style: const TextStyle(
                  color: Color(0xFF3F4D46),
                  height: 1.7,
                  fontSize: 15,
                ),
              ),
            ),
          const SizedBox(height: 20),
          if (_loading)
            const LinearProgressIndicator()
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    initialValue: _categoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: '카테고리',
                      border: OutlineInputBorder(),
                    ),
                    hint: const Text('카테고리 선택'),
                    items: [
                      const DropdownMenuItem<int>(
                        value: null,
                        child: Text('미분류'),
                      ),
                      ..._categories.map(
                        (category) => DropdownMenuItem<int>(
                          value: category.id,
                          child: Text(category.name),
                        ),
                      ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _categoryId = value),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _keywordsController,
                    maxLength: 500,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      labelText: '검색 키워드',
                      prefixIcon: Icon(Icons.sell_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_saving ? '저장 중…' : '변경 저장'),
          ),
        ],
      ),
    ),
  );
}

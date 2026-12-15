import 'package:flutter/material.dart';

import '../models/question_category.dart';
import '../models/saved_question.dart';
import '../services/question_service.dart';
import '../theme/app_colors.dart';
import '../utils/display_text_formatter.dart';
import 'category_manager_screen.dart';
import 'question_detail_screen.dart';
import '../widgets/math_text.dart';

class QuestionListScreen extends StatefulWidget {
  const QuestionListScreen({super.key});

  @override
  State<QuestionListScreen> createState() => _QuestionListScreenState();
}

class _QuestionListScreenState extends State<QuestionListScreen> {
  final _service = QuestionService();
  List<QuestionCategory> _categories = [];
  List<SavedQuestion> _questions = [];
  int? _selectedCategoryId;
  String _searchTerm = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final categories = await _service.getCategories();
      final questions = await _service.getQuestions(
        categoryId: _selectedCategoryId,
      );
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _questions = questions;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _selectCategory(int? id) async {
    setState(() => _selectedCategoryId = id);
    await _load();
  }

  Future<void> _manageCategories() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CategoryManagerScreen()),
    );
    if (changed == true) await _load();
  }

  Future<void> _openQuestion(SavedQuestion question) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => QuestionDetailScreen(question: question),
      ),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('문제 목록', style: TextStyle(fontWeight: FontWeight.w800)),
      backgroundColor: AppColors.paper,
      actions: [
        IconButton(
          tooltip: '새로고침',
          onPressed: _load,
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: '카테고리 관리',
          onPressed: _manageCategories,
          icon: const Icon(Icons.folder_open_outlined),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int?>(
                  initialValue: _selectedCategoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '카테고리',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('전체'),
                    ),
                    ..._categories.map(
                      (category) => DropdownMenuItem<int?>(
                        value: category.id,
                        child: Text(category.name),
                      ),
                    ),
                  ],
                  onChanged: _selectCategory,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: TextField(
                  onChanged: (value) => setState(() => _searchTerm = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: '키워드 검색',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchTerm.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '검색어 지우기',
                            onPressed: () => setState(() => _searchTerm = ''),
                            icon: const Icon(Icons.close),
                          ),
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    ),
  );

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _MessageState(message: _error!, onRetry: _load);
    }
    if (_questions.isEmpty) {
      return const _MessageState(
        message: '저장된 문제가 없어요.\n사진을 찍어 풀이한 뒤 카테고리에 저장해 보세요.',
      );
    }

    final query = _searchTerm.trim().toLowerCase();
    final visibleQuestions = query.isEmpty
        ? _questions
        : _questions
              .where(
                (question) => question.keywords.toLowerCase().contains(query),
              )
              .toList();
    if (visibleQuestions.isEmpty) {
      return const _MessageState(
        message: '검색 결과가 없어요.\n문제에 저장한 키워드로 다시 검색해 보세요.',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: visibleQuestions.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final question = visibleQuestions[index];
          final categoryName = question.categoryName ?? '미분류';
          final keywords = question.keywords.trim();
          final explanationPreview =
              DisplayTextFormatter.format(
                question.explanation,
              ).replaceAllMapped(
                RegExp(r'\\\[(.*?)\\\]', dotAll: true),
                (match) => r'\(' + (match.group(1) ?? '') + r'\)',
              );
          return Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.all(10),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  _service.imageUri(question.imagePath).toString(),
                  width: 68,
                  height: 68,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 68,
                    height: 68,
                    color: const Color(0xFFE4EFE8),
                    child: const Icon(Icons.image_not_supported_outlined),
                  ),
                ),
              ),
              title: Text(
                keywords.isEmpty ? categoryName : '$categoryName - $keywords',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: MathText(
                text: explanationPreview,
                maxLines: 2,
                style: const TextStyle(
                  color: Color(0xFF52615A),
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openQuestion(question),
            ),
          );
        },
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.menu_book_outlined,
            size: 42,
            color: AppColors.green,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('다시 불러오기')),
          ],
        ],
      ),
    ),
  );
}

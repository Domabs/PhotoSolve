import 'package:flutter/material.dart';

import '../models/question_category.dart';
import '../services/question_service.dart';
import '../theme/app_colors.dart';
import '../widgets/category_name_dialog.dart';

class CategoryManagerScreen extends StatefulWidget {
  const CategoryManagerScreen({super.key});

  @override
  State<CategoryManagerScreen> createState() => _CategoryManagerScreenState();
}

class _CategoryManagerScreenState extends State<CategoryManagerScreen> {
  final _service = QuestionService();
  List<QuestionCategory> _categories = [];
  bool _loading = true;
  bool _savingOrder = false;
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      // Keep the keyed reorderable list mounted while editing or refreshing.
      _loading = _categories.isEmpty;
      _error = null;
    });
    try {
      final categories = await _service.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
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

  Future<String?> _askName({String? initial}) => showDialog<String>(
    context: context,
    builder: (_) => CategoryNameDialog(initialValue: initial),
  );

  Future<void> _add() async {
    final name = await _askName();
    if (name == null || name.isEmpty) return;
    try {
      await _service.createCategory(name);
      _changed = true;
      await _load();
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _edit(QuestionCategory category) async {
    final name = await _askName(initial: category.name);
    if (name == null || name.isEmpty || name == category.name) return;
    try {
      await _service.updateCategory(category.id, name);
      _changed = true;
      await _load();
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _delete(QuestionCategory category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('카테고리 삭제'),
        content: Text(
          '“${category.name}”을(를) 삭제할까요? 저장된 문제는 삭제되지 않고 미분류로 바뀝니다.',
        ),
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
      await _service.deleteCategory(category.id);
      _changed = true;
      await _load();
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_savingOrder) return;
    if (newIndex > oldIndex) newIndex -= 1;
    final previous = List<QuestionCategory>.of(_categories);
    final reordered = List<QuestionCategory>.of(_categories);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    setState(() {
      _categories = reordered;
      _savingOrder = true;
    });
    try {
      await _service.reorderCategories(
        reordered.map((item) => item.id).toList(),
      );
      _changed = true;
    } catch (error) {
      if (mounted) setState(() => _categories = previous);
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _savingOrder = false);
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
      title: const Text('카테고리 관리'),
      backgroundColor: AppColors.paper,
      leading: BackButton(onPressed: () => Navigator.pop(context, _changed)),
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _add,
      icon: const Icon(Icons.add),
      label: const Text('카테고리 추가'),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? _ErrorState(message: _error!, onRetry: _load)
        : _categories.isEmpty
        ? const Center(child: Text('카테고리를 추가해 주세요.'))
        : ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            itemCount: _categories.length,
            buildDefaultDragHandles: false,
            onReorder: _reorder,
            itemBuilder: (context, index) {
              final category = _categories[index];
              return Card(
                key: ValueKey(category.id),
                child: ListTile(
                  leading: ReorderableDragStartListener(
                    index: index,
                    child: const Icon(Icons.drag_handle),
                  ),
                  title: Text(category.name),
                  subtitle: category.isDefault ? const Text('기본 카테고리') : null,
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: '이름 수정',
                        onPressed: () => _edit(category),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: '삭제',
                        onPressed: _savingOrder
                            ? null
                            : () => _delete(category),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 36),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('다시 불러오기')),
        ],
      ),
    ),
  );
}

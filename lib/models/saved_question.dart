class SavedQuestion {
  const SavedQuestion({
    required this.id,
    required this.imagePath,
    required this.mimeType,
    required this.explanation,
    required this.createdAt,
    required this.categoryId,
    required this.categoryName,
    this.keywords = '',
  });

  final int id;
  final String imagePath;
  final String mimeType;
  final String explanation;
  final DateTime? createdAt;
  final int? categoryId;
  final String? categoryName;
  final String keywords;

  factory SavedQuestion.fromJson(Map<String, dynamic> json) => SavedQuestion(
    id: int.parse(json['id'].toString()),
    imagePath: json['imagePath'] as String,
    mimeType: json['mimeType'] as String,
    explanation: json['explanation'] as String? ?? '',
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    categoryId: json['categoryId'] == null
        ? null
        : int.tryParse(json['categoryId'].toString()),
    categoryName: json['categoryName'] as String?,
    keywords: json['keywords'] as String? ?? '',
  );
}

class QuestionCategory {
  const QuestionCategory({
    required this.id,
    required this.name,
    required this.isDefault,
  });

  final int id;
  final String name;
  final bool isDefault;

  factory QuestionCategory.fromJson(Map<String, dynamic> json) =>
      QuestionCategory(
        id: int.parse(json['id'].toString()),
        name: json['name'] as String,
        isDefault:
            json['isDefault'] == true || json['isDefault'].toString() == '1',
      );
}

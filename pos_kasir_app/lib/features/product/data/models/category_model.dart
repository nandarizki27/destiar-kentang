import '../../domain/entities/category.dart';

class CategoryModel {
  const CategoryModel({required this.id, required this.name});

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(id: json['id'] as int, name: json['name'] as String);
  }

  final int id;
  final String name;

  Category toEntity() => Category(id: id, name: name);
}

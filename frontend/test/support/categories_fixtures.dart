import 'package:bastide/features/categories/domain/category.dart';

AppCategory testCategory({
  String id = 'c1',
  String? userId,
  String? parentId,
  String name = 'category.food',
  String kind = 'expense',
  String icon = 'utensils',
  String color = 'cat2',
  bool isSystem = true,
}) => AppCategory(
  id: id,
  userId: userId,
  parentId: parentId,
  name: name,
  kind: kind,
  icon: icon,
  color: color,
  isSystem: isSystem,
);

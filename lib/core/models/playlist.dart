import 'package:material_ui/material_ui.dart';

class PlaylistModel {
  const PlaylistModel({
    required this.id,
    required this.name,
    required this.description,
    required this.coverColorValue,
    this.coverImagePath,
    required this.trackIds,
    required this.createdAt,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String description;
  final int coverColorValue;
  final String? coverImagePath;
  final List<String> trackIds;
  final DateTime createdAt;
  final int sortOrder;

  Color get coverColor => Color(coverColorValue);

  PlaylistModel copyWith({
    String? id,
    String? name,
    String? description,
    int? coverColorValue,
    String? coverImagePath,
    bool clearCoverImagePath = false,
    List<String>? trackIds,
    DateTime? createdAt,
    int? sortOrder,
  }) {
    return PlaylistModel(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      coverColorValue: coverColorValue ?? this.coverColorValue,
      coverImagePath: clearCoverImagePath
          ? null
          : (coverImagePath ?? this.coverImagePath),
      trackIds: trackIds ?? this.trackIds,
      createdAt: createdAt ?? this.createdAt,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'cover_color': coverColorValue,
      'cover_image_path': coverImagePath,
      'created_at': createdAt.millisecondsSinceEpoch,
      'sort_order': sortOrder,
    };
  }

  factory PlaylistModel.fromDbMap(
    Map<String, Object?> map,
    List<String> trackIds, {
    int fallbackSortOrder = 0,
  }) {
    return PlaylistModel(
      id: map['id'] as String,
      name: map['name'] as String,
      description: (map['description'] as String?) ?? '',
      coverColorValue: (map['cover_color'] as int?) ?? 0xFF6366F1,
      coverImagePath: map['cover_image_path'] as String?,
      trackIds: trackIds,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      sortOrder: (map['sort_order'] as int?) ?? fallbackSortOrder,
    );
  }
}

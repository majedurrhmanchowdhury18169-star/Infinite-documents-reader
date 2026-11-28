class DocumentItem {
  final String path;
  final String name;
  final String extension;
  final int size;
  final DateTime lastModified;
  final bool isFavorite;
  final int lastReadPage;
  final double lastScrollOffset;

  const DocumentItem({
    required this.path,
    required this.name,
    required this.extension,
    required this.size,
    required this.lastModified,
    this.isFavorite = false,
    this.lastReadPage = 1,
    this.lastScrollOffset = 0.0,
  });

  DocumentItem copyWith({
    String? path,
    String? name,
    String? extension,
    int? size,
    DateTime? lastModified,
    bool? isFavorite,
    int? lastReadPage,
    double? lastScrollOffset,
  }) {
    return DocumentItem(
      path: path ?? this.path,
      name: name ?? this.name,
      extension: extension ?? this.extension,
      size: size ?? this.size,
      lastModified: lastModified ?? this.lastModified,
      isFavorite: isFavorite ?? this.isFavorite,
      lastReadPage: lastReadPage ?? this.lastReadPage,
      lastScrollOffset: lastScrollOffset ?? this.lastScrollOffset,
    );
  }

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    if (size < 1024 * 1024 * 1024) {
      return '${(size / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class RecycleBinItem {
  final String trashedPath;
  final String originalPath;
  final String name;
  final int size;
  final DateTime deletedAt;

  const RecycleBinItem({
    required this.trashedPath,
    required this.originalPath,
    required this.name,
    required this.size,
    required this.deletedAt,
  });
}

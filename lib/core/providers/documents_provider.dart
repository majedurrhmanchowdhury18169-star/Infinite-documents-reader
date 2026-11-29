import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants/supported_formats.dart';
import '../models/document_item.dart';
import '../models/sort_option.dart';
import '../platform/native_bridge.dart';
import '../services/local_database_service.dart';

class DocumentsState {
  final bool isLoading;
  final bool hasPermission;
  final List<DocumentItem> allDocuments;
  final HomeFilterChip selectedChip;
  final SortOption sortOption;
  final String searchQuery;
  final bool multiSelectMode;
  final Set<String> selectedPaths;

  const DocumentsState({
    this.isLoading = false,
    this.hasPermission = false,
    this.allDocuments = const [],
    this.selectedChip = HomeFilterChip.all,
    this.sortOption = SortOption.dateNewToOld,
    this.searchQuery = '',
    this.multiSelectMode = false,
    this.selectedPaths = const {},
  });

  DocumentsState copyWith({
    bool? isLoading,
    bool? hasPermission,
    List<DocumentItem>? allDocuments,
    HomeFilterChip? selectedChip,
    SortOption? sortOption,
    String? searchQuery,
    bool? multiSelectMode,
    Set<String>? selectedPaths,
  }) {
    return DocumentsState(
      isLoading: isLoading ?? this.isLoading,
      hasPermission: hasPermission ?? this.hasPermission,
      allDocuments: allDocuments ?? this.allDocuments,
      selectedChip: selectedChip ?? this.selectedChip,
      sortOption: sortOption ?? this.sortOption,
      searchQuery: searchQuery ?? this.searchQuery,
      multiSelectMode: multiSelectMode ?? this.multiSelectMode,
      selectedPaths: selectedPaths ?? this.selectedPaths,
    );
  }

  int countForChip(HomeFilterChip chip) {
    if (chip == HomeFilterChip.all) {
      return allDocuments
          .where((d) => !SupportedFormats.isImageExtension(d.extension))
          .length;
    }
    if (chip == HomeFilterChip.favorite) {
      return allDocuments.where((d) => d.isFavorite).length;
    }
    return allDocuments
        .where((d) => SupportedFormats.homeGroupForExtension(d.extension) == chip)
        .length;
  }

  int countForFormatLabel(String label) {
    return allDocuments
        .where((d) => SupportedFormats.matchesFormatLabel(d.extension, label))
        .length;
  }

  List<DocumentItem> get filteredDocuments {
    final query = searchQuery.trim().toLowerCase();
    final filtered = allDocuments.where((doc) {
      final matchesSearch =
          query.isEmpty || doc.name.toLowerCase().contains(query);
      if (!matchesSearch) return false;

      if (selectedChip == HomeFilterChip.all) {
        return !SupportedFormats.isImageExtension(doc.extension);
      }
      if (selectedChip == HomeFilterChip.favorite) return doc.isFavorite;
      return SupportedFormats.homeGroupForExtension(doc.extension) ==
          selectedChip;
    }).toList();

    filtered.sort((a, b) {
      switch (sortOption) {
        case SortOption.dateNewToOld:
          return b.lastModified.compareTo(a.lastModified);
        case SortOption.dateOldToNew:
          return a.lastModified.compareTo(b.lastModified);
        case SortOption.nameAToZ:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case SortOption.nameZToA:
          return b.name.toLowerCase().compareTo(a.name.toLowerCase());
        case SortOption.sizeSmallToLarge:
          return a.size.compareTo(b.size);
        case SortOption.sizeLargeToSmall:
          return b.size.compareTo(a.size);
      }
    });
    return filtered;
  }
}

class DocumentsNotifier extends StateNotifier<DocumentsState> {
  DocumentsNotifier() : super(const DocumentsState()) {
    initAndScan();
  }

  Future<void> initAndScan() async {
    state = state.copyWith(isLoading: true);
    final granted = await NativeBridge.hasStoragePermission();
    if (!granted) {
      await NativeBridge.requestStoragePermission();
      state = state.copyWith(isLoading: false, hasPermission: false);
      return;
    }
    await scanNow();
  }

  Future<void> scanNow() async {
    state = state.copyWith(isLoading: true, hasPermission: true);
    final rawList = await NativeBridge.scanDocuments();
    final favorites = await LocalDatabaseService.getFavorites();

    final docs = rawList.map((item) {
      final m = Map<String, dynamic>.from(item as Map);
      final path = (m['path'] ?? '').toString();
      final name = (m['name'] ?? '').toString();
      final ext = (m['extension'] ?? '').toString().toLowerCase();
      final size = (m['size'] as num?)?.toInt() ?? 0;
      final modMs = (m['lastModified'] as num?)?.toInt() ?? 0;
      return DocumentItem(
        path: path,
        name: name,
        extension: ext,
        size: size,
        lastModified: DateTime.fromMillisecondsSinceEpoch(modMs),
        isFavorite: favorites.contains(path),
      );
    }).toList();

    state = state.copyWith(isLoading: false, allDocuments: docs);
  }

  void setChip(HomeFilterChip chip) => state = state.copyWith(selectedChip: chip);
  void setSortOption(SortOption sort) => state = state.copyWith(sortOption: sort);
  void setSearchQuery(String q) => state = state.copyWith(searchQuery: q);

  void toggleMultiSelect() {
    state = state.copyWith(
      multiSelectMode: !state.multiSelectMode,
      selectedPaths: {},
    );
  }

  void toggleSelection(String path) {
    final next = Set<String>.from(state.selectedPaths);
    if (next.contains(path)) {
      next.remove(path);
    } else {
      next.add(path);
    }
    state = state.copyWith(selectedPaths: next);
  }

  Future<bool> toggleFavorite(String path) async {
    final idx = state.allDocuments.indexWhere((d) => d.path == path);
    if (idx == -1) return false;
    final nextFav = !state.allDocuments[idx].isFavorite;
    await LocalDatabaseService.setFavorite(path, nextFav);

    final updated = List<DocumentItem>.from(state.allDocuments);
    updated[idx] = updated[idx].copyWith(isFavorite: nextFav);
    state = state.copyWith(allDocuments: updated);
    return nextFav;
  }

  Future<bool> renameDocument(String oldPath, String newName) async {
    final newPath = await NativeBridge.renameFile(oldPath, newName);
    if (newPath == null) return false;
    await LocalDatabaseService.updatePathReferences(oldPath, newPath);
    final file = File(newPath);
    final updated = state.allDocuments.map((d) {
      if (d.path == oldPath) {
        return d.copyWith(
          path: newPath,
          name: file.uri.pathSegments.last,
          lastModified: DateTime.now(),
        );
      }
      return d;
    }).toList();
    state = state.copyWith(allDocuments: updated);
    return true;
  }

  Future<bool> moveToRecycleBin(DocumentItem doc) async {
    final trashedPath = await NativeBridge.moveToRecycleBin(doc.path);
    if (trashedPath == null) return false;
    await LocalDatabaseService.addToRecycleBin(
      RecycleBinItem(
        trashedPath: trashedPath,
        originalPath: doc.path,
        name: doc.name,
        size: doc.size,
        deletedAt: DateTime.now(),
      ),
    );
    state = state.copyWith(
      allDocuments: state.allDocuments.where((d) => d.path != doc.path).toList(),
    );
    return true;
  }
}

final documentsProvider =
    StateNotifierProvider<DocumentsNotifier, DocumentsState>(
  (ref) => DocumentsNotifier(),
);

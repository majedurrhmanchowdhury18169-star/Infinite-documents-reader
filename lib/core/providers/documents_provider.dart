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
    if (chip == HomeFilterChip.all) return allDocuments.length;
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

      if (selectedChip == HomeFilterChip.all) return true;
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

    final docs = rawList.map((m) {
      final path = m['path'] as String;
      return DocumentItem(
        path: path,

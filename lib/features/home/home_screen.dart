import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/supported_formats.dart';
import '../../core/models/document_item.dart';
import '../../core/models/sort_option.dart';
import '../../core/platform/native_bridge.dart';
import '../../core/providers/documents_provider.dart';
import '../../core/providers/recycle_bin_provider.dart';
import '../reader/reader_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  bool _isSearching = false;
  bool _showScrollTop = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _listScrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listScrollCtrl.addListener(() {
      final show = _listScrollCtrl.hasClients && _listScrollCtrl.offset > 220;
      if (show != _showScrollTop && mounted) {
        setState(() => _showScrollTop = show);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final docState = ref.read(documentsProvider);
      if (!docState.hasPermission) {
        ref.read(documentsProvider.notifier).initAndScan();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    _listScrollCtrl.dispose();
    super.dispose();
  }

  void _showSortSheet(SortOption current) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Sort by',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            ...SortOption.values.map(
              (opt) => RadioListTile<SortOption>(
                title: Text(opt.label),
                value: opt,
                groupValue: current,
                onChanged: (v) {
                  if (v != null) {
                    ref.read(documentsProvider.notifier).setSortOption(v);
                  }
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showRenameDialog(DocumentItem doc) async {
    final ctrl = TextEditingController(text: doc.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      final ok = await ref
          .read(documentsProvider.notifier)
          .renameDocument(doc.path, newName);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ok ? 'Renamed successfully' : 'Rename failed')),
        );
      }
    }
  }

  void _showFileDetails(DocumentItem doc) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('File Info / Details'),
        content: Text(
          'Name: ${doc.name}\n\nSize: ${doc.formattedSize}\n\nLast Modified: ${DateFormat('dd MMM yyyy, hh:mm a').format(doc.lastModified)}\n\nPath: ${doc.path}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showDocMenu(DocumentItem doc) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ReaderScreen(document: doc)),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Rename'),
              onTap: () {
                Navigator.pop(ctx);
                _showRenameDialog(doc);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('File Info / Details'),
              onTap: () {
                Navigator.pop(ctx);
                _showFileDetails(doc);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share'),
              onTap: () {
                Navigator.pop(ctx);
                Share.shareXFiles([XFile(doc.path)]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_to_home_screen_outlined),
              title: const Text('Add to home screen'),
              onTap: () async {
                Navigator.pop(ctx);
                final ok = await NativeBridge.pinShortcut(doc.path, doc.name);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? 'Added to home screen'
                          : 'Shortcut request sent'),
                    ),
                  );
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Move to Recycle Bin',
                  style: TextStyle(color: Colors.redAccent)),
              onTap: () async {
                Navigator.pop(ctx);
                final ok = await ref
                    .read(documentsProvider.notifier)
                    .moveToRecycleBin(doc);
                await ref.read(recycleBinProvider.notifier).load();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? 'Moved to Recycle Bin'
                          : 'Failed to move to Recycle Bin'),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  String _chipLabel(HomeFilterChip chip) {
    return switch (chip) {
      HomeFilterChip.all => 'All',
      HomeFilterChip.pdf => 'PDF',
      HomeFilterChip.word => 'Word',
      HomeFilterChip.excel => 'Excel',
      HomeFilterChip.ppt => 'PPT',
      HomeFilterChip.txt => 'TXT',
      HomeFilterChip.img => 'IMG',
      HomeFilterChip.favorite => 'Favorite',
    };
  }

  @override
  Widget build(BuildContext context) {
    final docState = ref.watch(documentsProvider);
    final docs = docState.filteredDocuments;

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search documents...',
                  border: InputBorder.none,
                ),
                onChanged: (v) =>
                    ref.read(documentsProvider.notifier).setSearchQuery(v),
              )
            : const Text(
                'Infinite Documents Reader',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchCtrl.clear();
                  ref.read(documentsProvider.notifier).setSearchQuery('');
                }
              });
            },
          ),
          IconButton(
            tooltip: 'Multi-select',
            icon: Icon(
              docState.multiSelectMode
                  ? Icons.checklist_rtl
                  : Icons.check_box_outlined,
              color: docState.multiSelectMode
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            onPressed: () =>
                ref.read(documentsProvider.notifier).toggleMultiSelect(),
          ),
          IconButton(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            onPressed: () => _showSortSheet(docState.sortOption),
          ),
        ],
      ),
      floatingActionButton: _showScrollTop
          ? FloatingActionButton.small(
              heroTag: 'scrollTopFab',
              onPressed: () => _listScrollCtrl.animateTo(
                0,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut,
              ),
              child: const Icon(Icons.keyboard_arrow_up),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      body: Column(
        children: [
          if (docState.multiSelectMode && docState.selectedPaths.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Theme.of(context).colorScheme.primary.withOpacity(0.15),
              child: Row(
                children: [
                  Text('${docState.selectedPaths.length} selected',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () {
                      final files = docState.selectedPaths
                          .map((p) => XFile(p))
                          .toList();
                      Share.shareXFiles(files);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline,
                        color: Colors.redAccent),
                    onPressed: () async {
                      final selectedDocs = docState.allDocuments
                          .where((d) => docState.selectedPaths.contains(d.path))
                          .toList();
                      for (final d in selectedDocs) {
                        await ref
                            .read(documentsProvider.notifier)
                            .moveToRecycleBin(d);
                      }
                      await ref.read(recycleBinProvider.notifier).load();
                      ref.read(documentsProvider.notifier).toggleMultiSelect();
                    },
                  ),
                ],
              ),
            ),
          SizedBox(
            height: 52,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              scrollDirection: Axis.horizontal,
              itemCount: HomeFilterChip.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final chip = HomeFilterChip.values[index];
                final count = docState.countForChip(chip);
                final selected = docState.selectedChip == chip;
                return ChoiceChip(
                  label: Text('${_chipLabel(chip)} ($count)'),
                  selected: selected,
                  onSelected: (_) =>
                      ref.read(documentsProvider.notifier).setChip(chip),
                );
              },
            ),
          ),
          Expanded(
            child: !docState.hasPermission
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.folder_shared_outlined, size: 64),
                          const SizedBox(height: 12),
                          const Text(
                            'Storage permission is needed to scan and open documents on your device.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () async {
                              await NativeBridge.requestStoragePermission();
                            },
                            child: const Text('Grant Storage Permission'),
                          ),
                          TextButton(
                            onPressed: () => ref
                                .read(documentsProvider.notifier)
                                .initAndScan(),
                            child: const Text('I already granted it — Scan Now'),
                          ),
                        ],
                      ),
                    ),
                  )
                : docState.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: () =>
                            ref.read(documentsProvider.notifier).scanNow(),
                        child: docs.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 120),
                                  Center(child: Text('No documents found')),
                                ],
                              )
                            : Scrollbar(
                                controller: _listScrollCtrl,
                                interactive: true,
                                thumbVisibility: true,
                                thickness: 7,
                                radius: const Radius.circular(8),
                                child: ListView.separated(
                                  controller: _listScrollCtrl,
                                  padding: const EdgeInsets.fromLTRB(
                                      14, 14, 18, 72),
                                  itemCount: docs.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final doc = docs[i];
                                    final selected = docState.selectedPaths
                                        .contains(doc.path);
                                    final dateStr = DateFormat('dd MMM yyyy')
                                        .format(doc.lastModified);

                                    return Card(
                                      child: ListTile(
                                        onTap: () {
                                          if (docState.multiSelectMode) {
                                            ref
                                                .read(
                                                    documentsProvider.notifier)
                                                .toggleSelection(doc.path);
                                          } else {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ReaderScreen(document: doc),
                                              ),
                                            );
                                          }
                                        },
                                        leading: docState.multiSelectMode
                                            ? Checkbox(
                                                value: selected,
                                                onChanged: (_) => ref
                                                    .read(documentsProvider
                                                        .notifier)
                                                    .toggleSelection(doc.path),
                                              )
                                            : Container(
                                                width: 44,
                                                height: 44,
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                      .withOpacity(0.15),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  doc.extension.toUpperCase(),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .primary,
                                                  ),
                                                ),
                                              ),
                                        title: Text(
                                          doc.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600),
                                        ),
                                        subtitle: Text(
                                            '${doc.formattedSize} • $dateStr'),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: Icon(
                                                doc.isFavorite
                                                    ? Icons.star
                                                    : Icons.star_border,
                                                color: doc.isFavorite
                                                    ? Colors.amber
                                                    : null,
                                              ),
                                              onPressed: () async {
                                                final fav = await ref
                                                    .read(documentsProvider
                                                        .notifier)
                                                    .toggleFavorite(doc.path);
                                                if (mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      duration: const Duration(
                                                          seconds: 1),
                                                      content: Text(fav
                                                          ? 'Added to Favorites'
                                                          : 'Removed from Favorites'),
                                                    ),
                                                  );
                                                }
                                              },
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.more_vert),
                                              onPressed: () =>
                                                  _showDocMenu(doc),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}

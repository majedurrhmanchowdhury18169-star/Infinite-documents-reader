import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/supported_formats.dart';
import '../../core/providers/documents_provider.dart';
import '../reader/reader_screen.dart';

class AllFormatsScreen extends ConsumerWidget {
  const AllFormatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docState = ref.watch(documentsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('All Format'),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 2.2,
        ),
        itemCount: SupportedFormats.allFormatLabels.length,
        itemBuilder: (context, index) {
          final label = SupportedFormats.allFormatLabels[index];
          final count = docState.countForFormatLabel(label);

          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              final matching = docState.allDocuments
                  .where((d) =>
                      SupportedFormats.matchesFormatLabel(d.extension, label))
                  .toList();
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => DraggableScrollableSheet(
                  expand: false,
                  initialChildSize: 0.6,
                  builder: (ctx, scrollCtrl) => Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          '$label Files ($count)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Expanded(
                        child: matching.isEmpty
                            ? const Center(child: Text('No files found'))
                            : ListView.builder(
                                controller: scrollCtrl,
                                itemCount: matching.length,
                                itemBuilder: (_, i) {
                                  final doc = matching[i];
                                  return ListTile(
                                    leading: const Icon(Icons.description),
                                    title: Text(doc.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    subtitle: Text(doc.formattedSize),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              ReaderScreen(document: doc),
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

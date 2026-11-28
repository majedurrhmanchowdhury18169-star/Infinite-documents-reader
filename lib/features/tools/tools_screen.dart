import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/models/document_item.dart';
import '../../core/providers/documents_provider.dart';
import '../../core/services/offline_pdf_service.dart';
import 'all_formats_screen.dart';
import 'pdf_preview_save_screen.dart';
import 'recycle_bin_screen.dart';
import 'widgets/cloud_fallback_dialog.dart';

class ToolsScreen extends ConsumerWidget {
  const ToolsScreen({super.key});

  Future<DocumentItem?> _pickDocument(
    BuildContext context,
    WidgetRef ref, {
    required List<String> allowedExts,
    required String title,
  }) async {
    final docs = ref
        .read(documentsProvider)
        .allDocuments
        .where((d) => allowedExts.contains(d.extension.toLowerCase()))
        .toList();

    if (docs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No ${allowedExts.join("/").toUpperCase()} files found.')),
      );
      return null;
    }

    return showModalBottomSheet<DocumentItem>(
      context: context,
      builder: (ctx) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: docs.length,
              itemBuilder: (_, i) {
                final doc =

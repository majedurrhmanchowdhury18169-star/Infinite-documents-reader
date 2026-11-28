import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/document_item.dart';
import '../platform/native_bridge.dart';
import '../services/local_database_service.dart';

class RecycleBinNotifier extends StateNotifier<List<RecycleBinItem>> {
  RecycleBinNotifier() : super([]) {
    load();
  }

  Future<void> load() async {
    state = await LocalDatabaseService.getRecycleBinItems();
  }

  Future<bool> restore(RecycleBinItem item) async {
    final ok = await NativeBridge.restoreFromRecycleBin(
        item.trashedPath, item.originalPath);
    if (ok) {
      await LocalDatabaseService.removeFromRecycleBin(item.trashedPath);
      await load();
    }
    return ok;
  }

  Future<bool> deletePermanently(RecycleBinItem item) async {
    final ok = await NativeBridge.deletePermanently(item.trashedPath);
    if (ok) {
      await LocalDatabaseService.removeFromRecycleBin(item.trashedPath);
      await load();
    }
    return ok;
  }
}

final recycleBinProvider =
    StateNotifierProvider<RecycleBinNotifier, List<RecycleBinItem>>(
  (ref) => RecycleBinNotifier(),
);

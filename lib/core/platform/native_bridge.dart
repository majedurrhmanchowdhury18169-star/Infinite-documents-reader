import 'dart:async';
import 'package:flutter/services.dart';

class NativeBridge {
  static const MethodChannel _channel =
      MethodChannel('com.infinitedocuments.reader/native');
  static const EventChannel _intentChannel =
      EventChannel('com.infinitedocuments.reader/intents');

  static Stream<String> get incomingFilesStream =>
      _intentChannel.receiveBroadcastStream().map((event) => event.toString());

  static Future<String?> getInitialOpenFile() async {
    return await _channel.invokeMethod<String>('getInitialOpenFile');
  }

  static Future<bool> hasStoragePermission() async {
    return await _channel.invokeMethod<bool>('hasStoragePermission') ?? false;
  }

  static Future<void> requestStoragePermission() async {
    await _channel.invokeMethod('requestStoragePermission');
  }

  static Future<List<dynamic>> scanDocuments() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('scanDocuments');
    if (raw == null) return [];
    return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<String?> renameFile(String oldPath, String newName) async {
    return await _channel.invokeMethod<String>('renameFile', {
      'oldPath': oldPath,
      'newName': newName,
    });
  }

  static Future<String?> moveToRecycleBin(String path) async {
    return await _channel.invokeMethod<String>('moveToRecycleBin', {
      'path': path,
    });
  }

  static Future<bool> restoreFromRecycleBin(
      String trashedPath, String originalPath) async {
    return await _channel.invokeMethod<bool>('restoreFromRecycleBin', {
          'trashedPath': trashedPath,
          'originalPath': originalPath,
        }) ??
        false;
  }

  static Future<bool> deletePermanently(String trashedPath) async {
    return await _channel.invokeMethod<bool>('deletePermanently', {
          'trashedPath': trashedPath,
        }) ??
        false;
  }

  static Future<bool> pinShortcut(String path, String title) async {
    return await _channel.invokeMethod<bool>('pinShortcut', {
          'path': path,
          'title': title,
        }) ??
        false;
  }

  static Future<void> openDefaultReaderSettings() async {
    await _channel.invokeMethod('openDefaultReaderSettings');
  }
}

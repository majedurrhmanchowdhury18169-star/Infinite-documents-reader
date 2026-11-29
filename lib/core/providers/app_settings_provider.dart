import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class AppSettingsState {
  final ThemeMode themeMode;
  final bool keepScreenOn;
  final String cloudServerUrl;

  const AppSettingsState({
    this.themeMode = ThemeMode.dark,
    this.keepScreenOn = false,
    this.cloudServerUrl = '',
  });

  AppSettingsState copyWith({
    ThemeMode? themeMode,
    bool? keepScreenOn,
    String? cloudServerUrl,
  }) {
    return AppSettingsState(
      themeMode: themeMode ?? this.themeMode,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      cloudServerUrl: cloudServerUrl ?? this.cloudServerUrl,
    );
  }
}

class AppSettingsNotifier extends StateNotifier<AppSettingsState> {
  AppSettingsNotifier() : super(const AppSettingsState()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt('theme_mode') ?? 2;
    final keepOn = prefs.getBool('keep_screen_on') ?? false;
    final url = prefs.getString('cloud_server_url') ?? '';

    if (keepOn) {
      await WakelockPlus.enable();
    }

    state = AppSettingsState(
      themeMode: ThemeMode.values[themeIndex.clamp(0, 2)],
      keepScreenOn: keepOn,
      cloudServerUrl: url,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode', mode.index);
    state = state.copyWith(themeMode: mode);
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('keep_screen_on', enabled);
    if (enabled) {
      await WakelockPlus.enable();
    } else {
      await WakelockPlus.disable();
    }
    state = state.copyWith(keepScreenOn: enabled);
  }

  Future<void> setCloudServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cloud_server_url', url.trim());
    state = state.copyWith(cloudServerUrl: url.trim());
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettingsState>(
  (ref) => AppSettingsNotifier(),
);

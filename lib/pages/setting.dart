import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pml/state/dark_mode.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final darkModeAsync = ref.watch(darkModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: darkModeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Gagal memuat tema: $err')),
        data: (isDark) => SwitchListTile(
          title: const Text('Mode Gelap'),
          value: isDark,
          onChanged: darkModeAsync.isLoading
              ? null
              : (_) {
                  ref.read(darkModeProvider.notifier).toggle();
                },
        ),
      ),
    );
  }
}
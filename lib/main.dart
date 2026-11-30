import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pml/data/sync.dart';
import 'package:pml/model/note.dart';
import 'package:pml/pages/note_detail.dart';
import 'package:pml/pages/setting.dart';
import 'package:pml/state/dark_mode.dart';
import 'package:pml/state/note.dart';
import 'package:pml/widgets/note_tile.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

final GoRouter _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const MyHomePage(title: 'Note - Ferdi'),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/note/new',
      builder: (context, state) => const NoteDetailPage(),
    ),
    GoRoute(
      path: '/note/:id',
      builder: (context, state) {
        final noteId = int.tryParse(state.pathParameters['id'] ?? '');
        return NoteDetailPage(noteId: noteId);
      },
    ),
  ],
);

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final darkModeAsyncValue = ref.watch(darkModeProvider);
    final isDarkMode = darkModeAsyncValue.value ?? false;

    return MaterialApp.router(
      title: 'Offline Notes - Ferdi',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      routerConfig: _router,
    );
  }
}

class MyHomePage extends ConsumerStatefulWidget {
  final String title;

  const MyHomePage({super.key, required this.title});

  @override
  ConsumerState<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends ConsumerState<MyHomePage> {
  bool _isSyncing = false;

  Future<void> _syncAllNotes() async {
    if (_isSyncing) return;

    setState(() => _isSyncing = true);
    final syncResult = await ref.read(noteSyncServiceProvider).syncNotes();

    if (!mounted) return;

    if (!syncResult.isOnline) {
      setState(() => _isSyncing = false);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Perangkat Tidak Tersambung'),
          content: const Text(
            'Tidak ada koneksi internet. Catatan tetap disimpan lokal.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    ref.invalidate(noteAsyncProvider);
    setState(() => _isSyncing = false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Semua catatan berhasil disinkronkan.'),
      ),
    );
  }

  Future<void> _confirmDeleteNote(BuildContext context, Note note) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Note'),
        content: Text('Hapus "${note.title}"? Data tidak bisa dipulihkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (shouldDelete != true || !context.mounted) return;

    await ref.read(noteAsyncProvider.notifier).delete(note.id!);
    if (!context.mounted) return;

    final result = ref.read(noteAsyncProvider);
    if (result.hasError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus note: ${result.error}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final noteValue = ref.watch(noteAsyncProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
        actions: [
          TextButton.icon(
            onPressed: _isSyncing ? null : _syncAllNotes,
            icon: _isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: const Text('Sync All'),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: noteValue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Something went wrong: $error')),
        data: (notes) {
          if (notes.isEmpty) {
            return const Center(child: Text('Data Kosong'));
          }

          return ListView.builder(
            itemCount: notes.length,
            itemBuilder: (context, index) {
              final note = notes[index];
              return NoteTile(
                note: note,
                onTap: () {
                  if (note.id != null) {
                    context.push('/note/${note.id}');
                  }
                },
                onDelete: () => _confirmDeleteNote(context, note),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () => context.push('/note/new'),
      ),
    );
  }
}

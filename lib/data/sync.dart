import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pml/data/local/db.dart';
import 'package:pml/data/local/note.dart';
import 'package:pml/state/note.dart';
import 'package:sqflite/sqflite.dart';

class SyncResult {
  final bool isOnline;
  final int syncedCount;

  const SyncResult({
    required this.isOnline,
    required this.syncedCount,
  });
}

final noteSyncServiceProvider = Provider<NoteSyncService>((ref) {
  return NoteSyncService(
    noteRepository: ref.watch(noteRepositoryProvider),
  );
});

class NoteSyncService {
  final DatabaseHelper _databaseHelper;
  final NoteRepository _noteRepository;

  NoteSyncService({
    DatabaseHelper? databaseHelper,
    NoteRepository? noteRepository,
  })  : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
        _noteRepository =
            noteRepository ?? NoteRepository(databaseHelper: databaseHelper);

  Future<bool> hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('example.com')
          .timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Menyinkronkan catatan lokal yang masih dirty apabila perangkat online.
  Future<SyncResult> syncNotes() async {
    final isOnline = await hasInternetConnection();
    if (!isOnline) {
      return const SyncResult(isOnline: false, syncedCount: 0);
    }

    final dirtyCount = await _noteRepository.countDirty();
    if (dirtyCount > 0) {
      await _noteRepository.markAllSync();
    }

    return SyncResult(isOnline: true, syncedCount: dirtyCount);
  }

  /// Menyimpan daftar posts ke tabel cache lokal `cached_posts`.
  Future<void> cachePosts(List<Map<String, Object?>> posts) async {
    final db = await _databaseHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (final post in posts) {
        final id = (post['id'] as num?)?.toInt();
        if (id == null) continue;
        await txn.insert(
          'cached_posts',
          {
            'id': id,
            'payload': jsonEncode(post),
            'cached_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Mengambil seluruh posts yang tersimpan di cache lokal `cached_posts`.
  Future<List<Map<String, Object?>>> getCachedPosts() async {
    final db = await _databaseHelper.database;
    final rows = await db.query('cached_posts', orderBy: 'cached_at DESC');

    return rows.map((row) {
      final payload = row['payload']?.toString() ?? '{}';
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        return Map<String, Object?>.from(decoded);
      }
      return <String, Object?>{};
    }).toList();
  }

  Future<int> clearCachedPosts() async {
    final db = await _databaseHelper.database;
    return db.delete('cached_posts');
  }
}

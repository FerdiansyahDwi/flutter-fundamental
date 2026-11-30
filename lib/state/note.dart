import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pml/data/local/note.dart';
import 'package:pml/model/note.dart';

final noteRepositoryProvider = Provider<NoteRepository>((ref) {
  return NoteRepository();
});

final noteAsyncProvider =
    AsyncNotifierProvider<NoteAsyncNotifier, List<Note>>(
  NoteAsyncNotifier.new,
);

class NoteAsyncNotifier extends AsyncNotifier<List<Note>> {
  @override
  FutureOr<List<Note>> build() =>
      ref.watch(noteRepositoryProvider).fetchNotes();

  Future<void> create(Note note) async {
    await _persist(() => ref.read(noteRepositoryProvider).addNote(note));
  }

  Future<void> updateNote(Note note) async {
    await _persist(() => ref.read(noteRepositoryProvider).updateNote(note));
  }

  Future<void> delete(int id) async {
    await _persist(() => ref.read(noteRepositoryProvider).deleteNote(id));
  }

  Future<void> markAllSync() async {
    await _persist(() => ref.read(noteRepositoryProvider).markAllSync());
  }

  Future<void> _persist(Future<int> Function() operation) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await operation();
      return ref.read(noteRepositoryProvider).fetchNotes();
    });
  }
}
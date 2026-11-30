import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pml/data/local/note.dart';
import 'package:pml/model/note.dart';
import 'package:pml/state/note.dart';

class FakeNoteRepository extends NoteRepository {
  final List<Note> _notes;
  bool throwError;
  int _nextId = 1;

  FakeNoteRepository({
    List<Note>? initialNotes,
    this.throwError = false,
  }) : _notes = List<Note>.from(initialNotes ?? const []) {
    for (final note in _notes) {
      if (note.id != null && note.id! >= _nextId) {
        _nextId = note.id! + 1;
      }
    }
  }

  void _maybeThrow() {
    if (throwError) {
      throw Exception('Simulated repository error');
    }
  }

  @override
  Future<List<Note>> fetchNotes() async {
    _maybeThrow();
    return List<Note>.from(_notes);
  }

  @override
  Future<Note?> fetchNoteById(int id) async {
    _maybeThrow();
    for (final note in _notes) {
      if (note.id == id) return note;
    }
    return null;
  }

  @override
  Future<int> addNote(Note note) async {
    _maybeThrow();
    final assignedId = note.id ?? _nextId++;
    _notes.add(note.copyWith(id: assignedId));
    return assignedId;
  }

  @override
  Future<int> updateNote(Note note) async {
    _maybeThrow();
    final index = _notes.indexWhere((item) => item.id == note.id);
    if (index == -1) return 0;
    _notes[index] = note.copyWith(dirty: true);
    return 1;
  }

  @override
  Future<int> deleteNote(int id) async {
    _maybeThrow();
    final before = _notes.length;
    _notes.removeWhere((item) => item.id == id);
    return before - _notes.length;
  }

  @override
  Future<int> countDirty() async {
    _maybeThrow();
    return _notes.where((note) => note.dirty).length;
  }

  @override
  Future<int> markAllSync() async {
    _maybeThrow();
    var updated = 0;
    for (var i = 0; i < _notes.length; i++) {
      if (_notes[i].dirty) {
        _notes[i] = _notes[i].copyWith(dirty: false);
        updated++;
      }
    }
    return updated;
  }
}

void main() {
  group('Note model & serialization', () {
    test('Note.fromMap aman terhadap nilai null dan nilai default', () {
      final before = DateTime.now();
      final note = Note.fromMap({
        'id': null,
        'title': null,
        'body': null,
        'updated_at': null,
        'dirty': null,
      });
      final after = DateTime.now();

      expect(note.id, isNull);
      expect(note.title, '');
      expect(note.body, '');
      expect(note.dirty, isFalse);
      expect(
        note.updatedAt.isAfter(before.subtract(const Duration(seconds: 1))),
        isTrue,
      );
      expect(
        note.updatedAt.isBefore(after.add(const Duration(seconds: 1))),
        isTrue,
      );
    });

    test('Properti dirty bertahan dengan benar saat serialisasi toMap & fromMap',
        () {
      final timestamp = DateTime.utc(2026, 11, 30, 12, 0, 0);

      final dirtyNote = Note(
        id: 10,
        title: 'Catatan Dirty',
        body: 'Belum tersinkron',
        updatedAt: timestamp,
        dirty: true,
      );
      final dirtyMap = dirtyNote.toMap();
      expect(dirtyMap['dirty'], 1);

      final restoredDirty = Note.fromMap(dirtyMap);
      expect(restoredDirty.id, 10);
      expect(restoredDirty.title, 'Catatan Dirty');
      expect(restoredDirty.body, 'Belum tersinkron');
      expect(restoredDirty.updatedAt, timestamp);
      expect(restoredDirty.dirty, isTrue);

      final syncedNote = dirtyNote.copyWith(dirty: false);
      final syncedMap = syncedNote.toMap();
      expect(syncedMap['dirty'], 0);

      final restoredSynced = Note.fromMap(syncedMap);
      expect(restoredSynced.dirty, isFalse);
    });
  });

  group('noteAsyncProvider dengan FakeNoteRepository', () {
    test(
        'noteAsyncProvider menghasilkan AsyncData saat FakeNoteRepository mengembalikan data',
        () async {
      final fakeRepo = FakeNoteRepository(
        initialNotes: [
          Note(
            id: 1,
            title: 'Belajar Riverpod',
            body: 'Testing dengan FakeNoteRepository',
            updatedAt: DateTime.utc(2026, 11, 30),
            dirty: true,
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          noteRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      container.listen(noteAsyncProvider, (_, _) {});
      final notes = await container.read(noteAsyncProvider.future);

      final state = container.read(noteAsyncProvider);
      expect(state, isA<AsyncData<List<Note>>>());
      expect(notes, hasLength(1));
      expect(notes.first.title, 'Belajar Riverpod');
      expect(notes.first.dirty, isTrue);
    });

    test(
        'noteAsyncProvider menghasilkan AsyncError saat FakeNoteRepository melempar exception (throwError = true)',
        () async {
      final fakeRepo = FakeNoteRepository(throwError: true);

      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          noteRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      container.listen(noteAsyncProvider, (_, _) {});

      await expectLater(
        container.read(noteAsyncProvider.future),
        throwsA(isA<Exception>()),
      );

      final state = container.read(noteAsyncProvider);
      expect(state, isA<AsyncError<List<Note>>>());
      expect(state.hasError, isTrue);
    });
  });
}

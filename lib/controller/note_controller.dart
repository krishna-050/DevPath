import 'package:dev_path/Widgets/app_snackbar.dart';
import 'package:dev_path/models/note_model.dart';
import 'package:dev_path/services/user_storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

class NoteController extends GetxController {
  NoteController({UserStorageService? storage})
    : box = storage ?? UserStorageService.instance;

  final UserStorageService box;

  static const String _legacyNotesStorageKey = 'personal_notes_list';
  static const String _noteIdsKey = 'personal_note_ids';

  final RxList<NoteModel> notes = <NoteModel>[].obs;
  final RxString searchQuery = ''.obs;

  @override
  void onInit() {
    super.onInit();
    loadNotes();
  }

  List<NoteModel> _parseNotes(dynamic rawData) {
    if (rawData is! List) return [];
    return rawData
        .map((item) {
          if (item is Map) {
            return NoteModel.fromJson(Map<String, dynamic>.from(item));
          }
          return null;
        })
        .whereType<NoteModel>()
        .toList();
  }

  void loadNotes() {
    debugPrint(
      '[NoteController] loadNotes() '
      'activeUid=${box.activeUid?.substring(0, 8)}… '
      'isActive=${box.isActive}',
    );
    final rawIds = box.read(_noteIdsKey);
    if (rawIds is List) {
      final loaded = <NoteModel>[];
      for (final rawId in rawIds) {
        if (rawId is! String || box.read('note_deleted_$rawId') == true) {
          continue;
        }
        final rawNote = box.read('note_record_$rawId');
        if (rawNote is Map) {
          loaded.add(NoteModel.fromJson(Map<String, dynamic>.from(rawNote)));
        }
      }
      debugPrint('[NoteController] Loaded ${loaded.length} note(s) from per-note store.');
      notes.assignAll(loaded);
      return;
    }

    // Reads the per-user notes list written by earlier app versions. The
    // unknown-owner global legacy key is never consulted here.
    final legacy = _parseNotes(box.read(_legacyNotesStorageKey));
    debugPrint('[NoteController] Loaded ${legacy.length} note(s) from legacy list.');
    notes.assignAll(legacy);
  }

  void resetForAccountChange() {
    notes.clear();
    searchQuery.value = '';
  }

  void saveNotesToStorage() {
    final currentNotes = notes.toList(growable: false);
    final rawIds = box.read(_noteIdsKey);
    final previousIds = rawIds is List
        ? rawIds.whereType<String>().toSet()
        : _parseNotes(box.read(_legacyNotesStorageKey))
              .map((note) => note.id)
              .toSet();
    final currentIds = currentNotes.map((note) => note.id).toSet();

    for (final deletedId in previousIds.difference(currentIds)) {
      box.write('note_deleted_$deletedId', true);
    }
    for (final note in currentNotes) {
      box.write('note_deleted_${note.id}', false);
      box.write('note_record_${note.id}', note.toJson());
    }

    // This list is a local index, not a cloud record. Each note and tombstone
    // syncs under a separate stable logical key so edits do not replace peers.
    box.writeLocal(_noteIdsKey, currentIds.toList());
    // Keep the account-scoped compatibility snapshot for older local readers.
    box.writeLocal(
      _legacyNotesStorageKey,
      currentNotes.map((note) => note.toJson()).toList(),
    );
  }

  void addNote({
    required String roadmapTitle,
    required int stepId,
    required String stepTitle,
    required String title,
    required String content,
  }) {
    debugPrint(
      '[NoteController] addNote() '
      'activeUid=${box.activeUid?.substring(0, 8)}… '
      'isActive=${box.isActive}',
    );
    final nowIso = DateTime.now().toIso8601String();
    final newNote = NoteModel(
      id: '${DateTime.now().microsecondsSinceEpoch}_${notes.length}',
      roadmapTitle: roadmapTitle,
      stepId: stepId,
      stepTitle: stepTitle,
      title: title,
      content: content,
      createdAt: nowIso,
      updatedAt: nowIso,
    );

    notes.insert(0, newNote);
    saveNotesToStorage();

    AppSnackBar.show(
      title: 'Note Created',
      message: 'Personal learning note saved successfully.',
      duration: const Duration(seconds: 2),
    );
  }

  void updateNote({
    required String id,
    required String title,
    required String content,
  }) {
    final index = notes.indexWhere((note) => note.id == id);
    if (index != -1) {
      final oldNote = notes[index];
      final updatedNote = NoteModel(
        id: oldNote.id,
        roadmapTitle: oldNote.roadmapTitle,
        stepId: oldNote.stepId,
        stepTitle: oldNote.stepTitle,
        title: title,
        content: content,
        createdAt: oldNote.createdAt,
        updatedAt: DateTime.now().toIso8601String(),
      );

      notes[index] = updatedNote;
      saveNotesToStorage();

      AppSnackBar.show(
        title: 'Note Updated',
        message: 'Personal learning note updated.',
        duration: const Duration(seconds: 2),
      );
    }
  }

  void deleteNote(String id) {
    notes.removeWhere((note) => note.id == id);
    saveNotesToStorage();

    AppSnackBar.show(
      title: 'Note Deleted',
      message: 'Note removed from your collection.',
      duration: const Duration(seconds: 2),
    );
  }

  List<NoteModel> getNotesForStep(String roadmapTitle, int stepId) {
    return notes
        .where(
          (note) =>
              note.roadmapTitle.toLowerCase() == roadmapTitle.toLowerCase() &&
              note.stepId == stepId,
        )
        .toList();
  }

  List<NoteModel> get filteredNotes {
    if (searchQuery.value.trim().isEmpty) {
      return notes;
    }
    final query = searchQuery.value.toLowerCase().trim();
    return notes.where((note) {
      return note.title.toLowerCase().contains(query) ||
          note.content.toLowerCase().contains(query) ||
          note.roadmapTitle.toLowerCase().contains(query) ||
          note.stepTitle.toLowerCase().contains(query);
    }).toList();
  }
}

import 'package:dev_path/models/roadmap_model.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:dev_path/services/user_storage_service.dart';

class SavedController extends GetxController {
  SavedController({UserStorageService? storage})
    : box = storage ?? UserStorageService.instance;

  final UserStorageService box;

  final RxList<RoadmapModel> savedRoadmaps = <RoadmapModel>[].obs;

  static const String savedKey = 'saved_roadmap_ids';

  void resetForAccountChange() => savedRoadmaps.clear();

  // Load saved roadmaps from local storage
  void loadSavedRoadmaps(List<RoadmapModel> allRoadmaps) {
    debugPrint(
      '[SavedController] loadSavedRoadmaps() '
      'activeUid=${box.activeUid?.substring(0, 8)}… '
      'isActive=${box.isActive}',
    );
    final List<dynamic> savedIds = box.read(savedKey) ?? [];
    debugPrint('[SavedController] Loaded ${savedIds.length} saved roadmap id(s).');

    final savedList = allRoadmaps
        .where((roadmap) => savedIds.contains(roadmap.id))
        .toList();

    savedRoadmaps.assignAll(savedList);
  }

  // Save roadmap IDs to local storage
  void saveToStorage() {
    final savedIds = savedRoadmaps.map((roadmap) => roadmap.id).toList();
    debugPrint(
      '[SavedController] saveToStorage() '
      'activeUid=${box.activeUid?.substring(0, 8)}… '
      'isActive=${box.isActive} '
      'count=${savedIds.length}',
    );
    box.write(savedKey, savedIds);
  }

  void addToSaved(RoadmapModel roadmap) {
    if (!isSaved(roadmap)) {
      savedRoadmaps.add(roadmap);
      saveToStorage();
    }
  }

  void removeFromSaved(RoadmapModel roadmap) {
    savedRoadmaps.removeWhere((item) => item.id == roadmap.id);

    saveToStorage();
  }

  bool isSaved(RoadmapModel roadmap) {
    return savedRoadmaps.any((item) => item.id == roadmap.id);
  }

  void toggleSaved(RoadmapModel roadmap) {
    if (isSaved(roadmap)) {
      removeFromSaved(roadmap);
    } else {
      addToSaved(roadmap);
    }
  }
}

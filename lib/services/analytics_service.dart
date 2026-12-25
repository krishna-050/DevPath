
import 'package:firebase_analytics/firebase_analytics.dart';

class AnalyticsService {
  static final FirebaseAnalytics _analytics =
      FirebaseAnalytics.instance;

  // 1. User Login
  static Future<void> logLogin({
    required String method,
  }) async {
    await _analytics.logLogin(loginMethod: method);
  }

  // 2. User Sign Up
  static Future<void> logSignUp({
    required String method,
  }) async {
    await _analytics.logSignUp(signUpMethod: method);
  }

  // 3. Roadmap Opened
  static Future<void> logRoadmapOpened({
    required String roadmapId,
    required String roadmapName,
  }) async {
    await _analytics.logEvent(
      name: 'roadmap_opened',
      parameters: {
        'roadmap_id': roadmapId,
        'roadmap_name': roadmapName,
      },
    );
  }

  // 4. Learning Step Completed
  static Future<void> logStepCompleted({
    required String roadmapId,
    required String stepId,
  }) async {
    await _analytics.logEvent(
      name: 'step_completed',
      parameters: {
        'roadmap_id': roadmapId,
        'step_id': stepId,
      },
    );
  }

  // 5. Roadmap Bookmarked
  static Future<void> logRoadmapBookmarked({
    required String roadmapId,
  }) async {
    await _analytics.logEvent(
      name: 'roadmap_bookmarked',
      parameters: {
        'roadmap_id': roadmapId,
      },
    );
  }

  // 6. Learning Resource Clicked
  static Future<void> logResourceClicked({
    required String resourceName,
    required String resourceType,
  }) async {
    await _analytics.logEvent(
      name: 'resource_clicked',
      parameters: {
        'resource_name': resourceName,
        'resource_type': resourceType,
      },
    );
  }

  // 7. Note Created
  static Future<void> logNoteCreated() async {
    await _analytics.logEvent(
      name: 'note_created',
    );
  }

  // 8. Search Performed
  static Future<void> logSearch({
    required String searchTerm,
  }) async {
    await _analytics.logSearch(searchTerm: searchTerm);
  }

  // 9. User Logout
  static Future<void> logLogout() async {
    await _analytics.logEvent(
      name: 'logout',
    );
  }
}

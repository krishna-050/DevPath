import 'dart:math';

import 'package:dev_path/services/analytics_service.dart';
import 'package:dev_path/Widgets/app_snackbar.dart';
import 'package:dev_path/data/avatar_data.dart';
import 'package:dev_path/controller/note_controller.dart';
import 'package:dev_path/controller/progress_controller.dart';
import 'package:dev_path/controller/saved_controller.dart';
import 'package:dev_path/services/sync_service.dart';
import 'package:dev_path/services/user_storage_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthController extends GetxController {
  AuthController({
    FirebaseAuth? auth,
    GetStorage? localStorage,
    GoogleSignIn? googleSignIn,
    UserStorageService? userStorage,
    SyncService? syncService,
  }) : _auth = auth ?? FirebaseAuth.instance,
       storage = localStorage ?? GetStorage(),
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _userStorage = userStorage ?? UserStorageService.instance,
       _providedSyncService = syncService;

  final FirebaseAuth _auth;
  final GetStorage storage;
  final GoogleSignIn _googleSignIn;
  final UserStorageService _userStorage;
  final SyncService? _providedSyncService;

  SyncService? get _activeSyncService {
    if (_providedSyncService != null) return _providedSyncService;
    return Get.isRegistered<SyncService>() ? Get.find<SyncService>() : null;
  }

  bool _googleInitialized = false;

  Future<void> prepareAuthenticatedUser(User user) async {
    debugPrint(
      '[AuthController] prepareAuthenticatedUser() '
      'uid=${user.uid.substring(0, 8)}…',
    );
    final previousUid = _userStorage.activeUid;
    final previousSync = _activeSyncService;
    if (previousUid != null &&
        previousUid != user.uid &&
        previousSync != null) {
      debugPrint('[AuthController] Stopping sync for previous uid.');
      await previousSync.stop();
    }
    // Activate the UID FIRST so all subsequent writes are UID-scoped.
    await _userStorage.activate(user.uid);
    debugPrint(
      '[AuthController] UserStorageService activated for uid=${user.uid.substring(0, 8)}…',
    );

    if (Get.isRegistered<NoteController>()) {
      final controller = Get.find<NoteController>();
      controller.resetForAccountChange();
      controller.loadNotes();
      debugPrint('[AuthController] NoteController reset+loaded.');
    }
    if (Get.isRegistered<SavedController>()) {
      Get.find<SavedController>().resetForAccountChange();
      debugPrint('[AuthController] SavedController reset.');
    }
    if (Get.isRegistered<ProgressController>()) {
      // ProgressController reads from UserStorageService on demand.
      // Trigger a UI refresh so stale cached reads are discarded.
      Get.find<ProgressController>().progressUpdateTrigger.value++;
      debugPrint('[AuthController] ProgressController trigger incremented.');
    }
    final sync = syncServiceOrRegister();
    debugPrint(
      '[AuthController] Starting SyncService for uid=${user.uid.substring(0, 8)}…',
    );
    await sync.startForUser(user.uid);
    debugPrint('[AuthController] SyncService started.');
  }

  SyncService syncServiceOrRegister() =>
      _activeSyncService ?? Get.put(SyncService(), permanent: true);

  Future<void> _initializeGoogleSignIn() async {
    if (_googleInitialized) return;

    await _googleSignIn.initialize();
    _googleInitialized = true;
  }

  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = userCredential.user;

      if (user != null) {
        // Save user's name
        await user.updateDisplayName(name.trim());

        // Assign random avatar
        final randomAvatar =
            AvatarData.avatars[Random().nextInt(AvatarData.avatars.length)];

        await storage.write('profileAvatar_${user.uid}', randomAvatar);

        // Send verification email
        await user.sendEmailVerification();
      }
      await _trackAnalytics(() => AnalyticsService.logSignUp(method: 'email'));

      return true;
    } on FirebaseAuthException catch (e) {
      String message = 'Something went wrong';

      if (e.code == 'email-already-in-use') {
        message = 'This email is already registered';
      } else if (e.code == 'weak-password') {
        message = 'Password is too weak';
      } else if (e.code == 'invalid-email') {
        message = 'Invalid email address';
      } else if (e.code == 'too-many-requests') {
        message = 'Too many requests. Please try again later.';
      }

      AppSnackBar.show(
        title: 'Signup Failed',
        message: message,
        type: SnackBarType.error,
      );
      return false;
    } catch (e) {
      AppSnackBar.show(
        title: 'Error',
        message: 'Unable to complete signup. Please try again.',
        type: SnackBarType.error,
      );
      return false;
    }
  }

  Future<bool> login({required String email, required String password}) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      var user = _auth.currentUser;

      if (user != null) {
        // Refresh latest Firebase user data
        await user.reload();
        user = _auth.currentUser;

        // Block unverified users
        if (user == null || !user.emailVerified) {
          await _auth.signOut();

          AppSnackBar.show(
            title: 'Email Not Verified',
            message: 'Please verify your email before logging in.',
            type: SnackBarType.warning,
          );

          return false;
        }

        await storage.write('verifiedUser_${user.uid}', true);
        await prepareAuthenticatedUser(user);

        // Check whether avatar exists
        final avatarKey = 'profileAvatar_${user.uid}';

        final existingAvatar = storage.read(avatarKey);
        final avatar =
            existingAvatar ??
            AvatarData.avatars[Random().nextInt(AvatarData.avatars.length)];
        if (existingAvatar == null) await storage.write(avatarKey, avatar);
        if (_userStorage.read('profile_avatar') == null) {
          _userStorage.write('profile_avatar', avatar);
        }
      }

      await _trackAnalytics(() => AnalyticsService.logLogin(method: 'email'));

      return true;
    } on FirebaseAuthException catch (e) {
      String message = 'Something went wrong';

      if (e.code == 'user-not-found') {
        message = 'No account found with this email';
      } else if (e.code == 'wrong-password') {
        message = 'Incorrect password';
      } else if (e.code == 'invalid-email') {
        message = 'Invalid email address';
      } else if (e.code == 'invalid-credential') {
        message = 'Invalid email or password';
      } else if (e.code == 'too-many-requests') {
        message = 'Too many attempts. Try again later';
      }

      AppSnackBar.show(
        title: 'Login Failed',
        message: message,
        type: SnackBarType.error,
      );
      return false;
    } catch (e) {
      AppSnackBar.show(
        title: 'Error',
        message: 'Something went wrong',
        type: SnackBarType.error,
      );
      return false;
    }
  }

  Future<bool> signInWithGoogle() async {
    try {
      // Initialize Google Sign-In
      await _initializeGoogleSignIn();

      // Open Google account picker
      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate();

      // Get Google authentication token
      final GoogleSignInAuthentication googleAuth = googleUser.authentication;

      final idToken = googleAuth.idToken;

      if (idToken == null) {
        AppSnackBar.show(
          title: 'Google Sign-In Failed',
          message: 'Unable to get Google authentication token.',
          type: SnackBarType.error,
        );
        return false;
      }

      // Create Firebase credential
      final credential = GoogleAuthProvider.credential(idToken: idToken);

      // Sign in with Firebase
      final userCredential = await _auth.signInWithCredential(credential);

      final user = userCredential.user;

      if (user == null) {
        return false;
      }
      if (!user.emailVerified) {
        await _auth.signOut();
        AppSnackBar.show(
          title: 'Email Not Verified',
          message: 'Please verify your email before logging in.',
          type: SnackBarType.warning,
        );
        return false;
      }

      await storage.write('verifiedUser_${user.uid}', true);
      await prepareAuthenticatedUser(user);

      // Save avatar only if it doesn't already exist
      final avatarKey = 'profileAvatar_${user.uid}';

      final existingAvatar = storage.read(avatarKey);
      final avatar =
          existingAvatar ??
          AvatarData.avatars[Random().nextInt(AvatarData.avatars.length)];
      if (existingAvatar == null) await storage.write(avatarKey, avatar);
      if (_userStorage.read('profile_avatar') == null) {
        _userStorage.write('profile_avatar', avatar);
      }
      final isNewUser = userCredential.additionalUserInfo?.isNewUser ?? false;

      if (isNewUser) {
        await _trackAnalytics(
          () => AnalyticsService.logSignUp(method: 'google'),
        );
      } else {
        await _trackAnalytics(
          () => AnalyticsService.logLogin(method: 'google'),
        );
      }
      AppSnackBar.show(
        title: 'Welcome',
        message: 'Google Sign-In successful!',
        type: SnackBarType.success,
      );

      return true;
    } on FirebaseAuthException catch (e) {
      AppSnackBar.show(
        title: 'Google Sign-In Failed',
        message: e.message ?? 'Firebase authentication failed.',
        type: SnackBarType.error,
      );
      return false;
    } on GoogleSignInException catch (e) {
      debugPrint('GOOGLE SIGN-IN ERROR: ${e.code}');

      AppSnackBar.show(
        title: 'Google Sign-In Failed',
        message: 'Unable to sign in with Google.',
        type: SnackBarType.error,
      );
      return false;
    } catch (e) {
      debugPrint('GOOGLE SIGN-IN ERROR: $e');

      AppSnackBar.show(
        title: 'Error',
        message: 'Something went wrong. Please try again.',
        type: SnackBarType.error,
      );
      return false;
    }
  }

  Future<bool> logout() async {
    try {
      await _activeSyncService?.stop();
      if (Get.isRegistered<NoteController>()) {
        Get.find<NoteController>().resetForAccountChange();
      }
      if (Get.isRegistered<SavedController>()) {
        Get.find<SavedController>().resetForAccountChange();
      }
      _userStorage.deactivate();
      await _auth.signOut();
      await _googleSignIn.signOut();

      final isLoggedOut = _auth.currentUser == null;

      if (isLoggedOut) {
        await _trackAnalytics(() => AnalyticsService.logLogout());
      }

      debugPrint('LOGOUT SUCCESS: ${_auth.currentUser}');

      return isLoggedOut;
    } on FirebaseAuthException catch (e) {
      debugPrint('LOGOUT FIREBASE ERROR: ${e.code} - ${e.message}');

      AppSnackBar.show(
        title: 'Logout Failed',
        message: e.message ?? 'Please try again.',
        type: SnackBarType.error,
      );
      return false;
    } catch (e) {
      debugPrint('LOGOUT ERROR: $e');

      AppSnackBar.show(
        title: 'Logout Failed',
        message: 'Unable to logout. Please try again.',
        type: SnackBarType.error,
      );
      return false;
    }
  }

  Future<bool> deleteUnverifiedAccount() async {
    try {
      final user = _auth.currentUser;

      if (user == null) return true;

      await user.reload();

      final currentUser = _auth.currentUser;

      if (currentUser == null) return true;

      // Verified account ko galti se delete nahi karna.
      if (currentUser.emailVerified) {
        AppSnackBar.show(
          title: 'Already Verified',
          message: 'Your email is already verified.',
          type: SnackBarType.info,
        );
        return false;
      }

      final avatarKey = 'profileAvatar_${currentUser.uid}';

      await currentUser.delete();
      await storage.remove(avatarKey);

      return true;
    } on FirebaseAuthException catch (e) {
      AppSnackBar.show(
        title: 'Unable to Cancel Signup',
        message: e.message ?? 'Please try again.',
        type: SnackBarType.error,
      );
      return false;
    } catch (_) {
      AppSnackBar.show(
        title: 'Error',
        message: 'Unable to cancel signup. Please try again.',
        type: SnackBarType.error,
      );
      return false;
    }
  }

  Future<bool> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());

      AppSnackBar.show(
        title: 'Email Sent',
        message: 'Password reset link has been sent to your email.',
        type: SnackBarType.success,
      );

      return true;
    } on FirebaseAuthException catch (e) {
      AppSnackBar.show(
        title: 'Reset Failed',
        message: e.message ?? 'Unable to send password reset email.',
        type: SnackBarType.error,
      );

      return false;
    } catch (e) {
      AppSnackBar.show(
        title: 'Error',
        message: 'Something went wrong. Please try again.',
        type: SnackBarType.error,
      );

      return false;
    }
  }

  Future<bool> updateProfileName(String newName) async {
    try {
      final user = _auth.currentUser;

      if (user == null) return false;

      await user.updateDisplayName(newName.trim());
      _userStorage.write('profile_display_name', newName.trim());
      await user.reload();

      return _auth.currentUser?.displayName == newName.trim();
    } on FirebaseAuthException catch (e) {
      AppSnackBar.show(
        title: 'Update Failed',
        message: e.message ?? 'Could not update name.',
        type: SnackBarType.error,
      );
      return false;
    } catch (e) {
      AppSnackBar.show(
        title: 'Error',
        message: 'Unable to update profile. Please try again.',
        type: SnackBarType.error,
      );
      return false;
    }
  }

  Future<bool> updateAvatar(String newAvatarPath) async {
    try {
      final user = _auth.currentUser;

      if (user == null) return false;

      await storage.write('profileAvatar_${user.uid}', newAvatarPath);
      _userStorage.write('profile_avatar', newAvatarPath);

      return true;
    } catch (e) {
      AppSnackBar.show(
        title: 'Avatar Update Failed',
        message: 'Unable to update avatar. Please try again.',
        type: SnackBarType.error,
      );
      return false;
    }
  }

  Future<void> _trackAnalytics(Future<void> Function() event) async {
    try {
      await event();
    } catch (e) {
      debugPrint('[Analytics] Tracking failed: $e');
    }
  }
}

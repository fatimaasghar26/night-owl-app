import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../demo/demo_mode.dart';
import '../models/app_user.dart';
import 'auth_service.dart';
import 'notification_service.dart';
import 'user_service.dart';
import 'walk_tracker.dart';

enum AuthStage { loading, signedOut, needsEmailVerification, needsProfile, ready }

/// Tracks who is signed in and whether they have passed verification and
/// set up their profile. Drives the top-level navigation in [AuthGate].
class AppState extends ChangeNotifier {
  AppState() {
    _authSub = AuthService.instance.userChanges.listen(_onUser);
    // The demo-mode mock auth emits its initial state before we subscribe.
    if (DemoMode.enabled) _onUser(AuthService.instance.currentUser);
  }

  late final StreamSubscription<User?> _authSub;
  StreamSubscription<AppUser?>? _profileSub;

  AuthStage stage = AuthStage.loading;
  User? authUser;
  AppUser? profile;
  String? _profileUid;

  /// Whether the profile stream has delivered its first answer for
  /// [_profileUid]. Until then the profile is unknown, not missing.
  bool _profileLoaded = false;

  /// The signed-in, verified user. Only valid once [stage] is ready.
  AppUser get me => profile!;

  Future<void> _onUser(User? user) async {
    authUser = user;
    if (user == null) {
      await _profileSub?.cancel();
      _profileSub = null;
      _profileUid = null;
      _profileLoaded = false;
      profile = null;
      await NotificationService.instance.detach();
      await WalkTracker.instance.stop();
      _set(AuthStage.signedOut);
      return;
    }
    if (!AuthService.isVerified(user)) {
      _set(AuthStage.needsEmailVerification);
      return;
    }
    if (_profileUid == user.uid) {
      // Already listening; just re-evaluate (e.g. after email verification).
      _evaluateProfile();
      return;
    }
    _profileUid = user.uid;
    _profileLoaded = false;
    profile = null;
    _set(AuthStage.loading);
    try {
      // Refresh the ID token so Firestore rules see the new email_verified claim.
      await user.getIdToken(true);
      await UserService.instance.ensureProfile(user);
    } catch (e) {
      debugPrint('ensureProfile failed: $e');
    }
    await _profileSub?.cancel();
    _profileSub = UserService.instance.profileStream(user.uid).listen((p) {
      profile = p;
      _profileLoaded = true;
      _evaluateProfile();
    });
  }

  void _evaluateProfile() {
    // Refreshing the login token on start-up makes Firebase report the user
    // again while the profile is still loading. Deciding then would wrongly
    // show the profile (CNIC) setup page for a moment, so keep loading.
    if (!_profileLoaded) {
      _set(AuthStage.loading);
      return;
    }
    final p = profile;
    if (p == null || p.name.trim().isEmpty || !p.hasGender) {
      _set(AuthStage.needsProfile);
    } else {
      NotificationService.instance.attach(p.uid);
      _set(AuthStage.ready);
    }
  }

  void _set(AuthStage s) {
    stage = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub.cancel();
    _profileSub?.cancel();
    super.dispose();
  }
}

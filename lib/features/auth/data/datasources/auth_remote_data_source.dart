import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/data/offline_sync_queue.dart';
import '../../../../core/data/queued_upload.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/network/cpanel_storage_client.dart';
import '../../../../core/network/firestore_service.dart';
import '../../../../core/platform/app_platform.dart';
import '../models/user_model.dart';
import '../../../notifications/data/services/push_token_service.dart';

class AuthRemoteDataSource {
  final SharedPreferences prefs;
  final fb.FirebaseAuth? auth;
  final FirestoreService? firestoreService;
  final CPanelStorageClient? storageClient;

  /// Injectable GoogleSignIn (tests pass a recording fake). When null,
  /// one shared instance is created lazily with the server client id.
  /// A single shared instance matters: the Google session cleared by
  /// signOut() must be the same session signInWithGoogle() used, or
  /// the next sign-in silently reuses the previous account.
  final GoogleSignIn? googleSignIn;

  /// Phase B (B3): the persisted pending-write store. When set, a
  /// failed profile-photo upload is queued instead of filed as a
  /// made-up URL.
  final OfflineSyncQueue? syncQueue;
  final FirebaseFirestore? firestore;

  static const String adminMobileBlockedMessage =
      'Admin accounts can only sign in on the Admin Web Panel.';

  static const String _isLoggedInKey = 'rentalhub_is_logged_in';
  static const String _onboardingCompletedKey = 'rentalhub_onboarding_completed';
  static const String _roleKey = 'rentalhub_locked_role';
  static const String _fullNameKey = 'rentalhub_user_full_name';
  static const String _phoneKey = 'rentalhub_user_phone';
  static const String _emailKey = 'rentalhub_user_email';
  static const String _uidKey = 'rentalhub_user_uid';
  static const String _profilePhotoKey = 'rentalhub_user_profile_photo';

  // Audit SH-N11: the Google OAuth client ID lived inline at the
  // sign-in call. It is a PUBLIC client ID (not a secret — it ships
  // in every OAuth redirect), but it is environment config, so it
  // lives here as one named constant instead of a string literal.
  // Firebase project rentalhub-pk (2026-11-29 migration): the web
  // client ID below must match the current project's google-services
  // client_type 3 entry, or sign-in fails with ApiException: 10.
  static const String googleServerClientId =
      '1060084252462-hi4pkigvh9uvfvkiquqlrmmr07aapigo.apps.googleusercontent.com';

  GoogleSignIn? _sharedGoogleSignIn;

  /// The one GoogleSignIn instance for this data source: the injected
  /// fake in tests, otherwise a lazily created instance reused by
  /// both sign-in and sign-out.
  GoogleSignIn get _googleSignInInstance =>
      googleSignIn ??
      (_sharedGoogleSignIn ??= GoogleSignIn(
        serverClientId: googleServerClientId,
      ));

  /// Whether a Google session may exist for this user. Cheap signals
  /// first (no platform calls): a Google account signed in through
  /// this data source, or a Firebase user linked with a Google
  /// provider. Only an explicitly injected GoogleSignIn (the test
  /// seam — production never injects one) is asked via isSignedIn(),
  /// so production sign-out for email/password users never touches
  /// the Google plugin at all.
  Future<bool> _mayHaveGoogleSession() async {
    final googleCurrentUser =
        googleSignIn?.currentUser ?? _sharedGoogleSignIn?.currentUser;
    if (googleCurrentUser != null) return true;
    final hasGoogleProvider = auth?.currentUser?.providerData.any(
          (info) => info.providerId == 'google.com',
        ) ??
        false;
    if (hasGoogleProvider) return true;
    if (googleSignIn != null) return googleSignIn!.isSignedIn();
    return false;
  }

  bool get isLoggedIn => prefs.getBool(_isLoggedInKey) ?? (auth?.currentUser != null);
  bool get isOnboardingCompleted => prefs.getBool(_onboardingCompletedKey) ?? false;
  String? get lockedRole => prefs.getString(_roleKey);
  String get fullName => prefs.getString(_fullNameKey) ?? '';
  String get phoneNumber => prefs.getString(_phoneKey) ?? '';
  String get email => prefs.getString(_emailKey) ?? (auth?.currentUser?.email ?? '');
  String? get profilePhotoUrl => prefs.getString(_profilePhotoKey);
  bool get hasProfileInfo => fullName.trim().isNotEmpty && phoneNumber.trim().isNotEmpty;

  /// Phone-test #2: restores the Firestore profile into the local
  /// prefs cache after a successful sign-in. A fresh device (or
  /// cleared app data) has no role/onboarding state locally, but the
  /// `users/{uid}` doc does — without this restore the guard sends
  /// every returning user back to the role screen. Best-effort: a
  /// missing doc (offline read failure) or a prefs failure keeps the
  /// current behaviour instead of blocking sign-in. Local values win
  /// when present (the locked role is immutable); only missing fields
  /// are filled, and onboarding is only ever flipped to completed.
  Future<void> _restoreProfileFromRemote(UserModel? remote) async {
    if (remote == null) return;
    try {
      if ((prefs.getString(_roleKey) ?? '').isEmpty &&
          remote.role != null &&
          remote.role!.isNotEmpty) {
        await prefs.setString(_roleKey, remote.role!);
      }
      if (remote.isOnboardingCompleted) {
        await prefs.setBool(_onboardingCompletedKey, true);
      }
      if ((prefs.getString(_fullNameKey) ?? '').isEmpty &&
          remote.fullName.trim().isNotEmpty) {
        await prefs.setString(_fullNameKey, remote.fullName.trim());
      }
      if ((prefs.getString(_phoneKey) ?? '').isEmpty &&
          remote.phoneNumber.trim().isNotEmpty) {
        await prefs.setString(_phoneKey, remote.phoneNumber.trim());
      }
    } catch (_) {
      debugPrint('Profile restore notice: could not cache remote profile');
    }
  }

  Future<void> setLoggedIn(bool value) async => await prefs.setBool(_isLoggedInKey, value);
  Future<void> setOnboardingCompleted(bool value) async {
    await prefs.setBool(_onboardingCompletedKey, value);
    final uid = auth?.currentUser?.uid ?? prefs.getString(_uidKey);
    if (value && uid != null && uid.isNotEmpty && firestoreService != null) {
      try {
        await firestoreService!.setDocument(
          'users',
          uid,
          {'is_onboarding_completed': true},
          merge: true,
        );
      } catch (e) {
        debugPrint('Firestore setOnboardingCompleted error: $e');
      }
    }
  }

  Future<void> saveProfileInfo({
    required String fullName,
    required String phone,
    File? profilePhotoFile,
  }) async {
    await prefs.setString(_fullNameKey, fullName.trim());
    await prefs.setString(_phoneKey, phone.trim());

    // Audit SH-C1: there is no demo fallback uid any more. Saving a
    // profile with no signed-in user and no cached uid used to file
    // the record under a hardcoded demo identity. That path now
    // fails closed instead.
    final uid = auth?.currentUser?.uid ?? prefs.getString(_uidKey);
    if (uid == null || uid.isEmpty) {
      throw const ServerException(message: 'Authentication unavailable');
    }

    String? photoUrl = prefs.getString(_profilePhotoKey);

    // Upload to cPanel if image file provided.
    // Phase B (B3): a failed upload is queued (the photo lands on
    // sync) — never a made-up signed URL filed as the user's photo.
    if (profilePhotoFile != null && storageClient != null) {
      try {
        if (await profilePhotoFile.exists()) {
          final fileKey = await storageClient!.uploadFile(
            file: profilePhotoFile,
            userUid: uid,
            folder: 'profile',
          );
          photoUrl = storageClient!.getSignedMediaUrl(fileKey, uid);
        }
      } catch (e) {
        debugPrint('cPanel profile upload notice: $e (queuing for sync)');
        final queue = syncQueue;
        if (queue != null && await profilePhotoFile.exists()) {
          await enqueueUpload(
            file: profilePhotoFile,
            userUid: uid,
            folder: 'profile',
            queue: queue,
            targetCollection: 'users',
            targetDocId: uid,
            targetField: 'profile_photo_url',
          );
        }
      }
      if (photoUrl != null) {
        await prefs.setString(_profilePhotoKey, photoUrl);
      }
    }

    final existingUser = firestoreService != null ? await firestoreService!.getUser(uid) : null;
    final user = UserModel(
      uid: uid,
      email: prefs.getString(_emailKey) ?? (auth?.currentUser?.email ?? ''),
      fullName: fullName.trim(),
      phoneNumber: phone.trim(),
      profilePhotoUrl: photoUrl ?? existingUser?.profilePhotoUrl,
      role: prefs.getString(_roleKey) ?? existingUser?.role,
      isVerified: existingUser?.isVerified ?? false,
      // Audit SH-M5: the stored score is only the offline fallback
      // for the live computation — it defaults to 3.5 (a verified
      // new customer), never 5.0 (a perfect record).
      trustScore: existingUser?.trustScore ?? 3.5,
      totalTrips: existingUser?.totalTrips ?? 0,
      isOnboardingCompleted: isOnboardingCompleted || (existingUser?.isOnboardingCompleted ?? false),
    );

    if (firestoreService != null) {
      await firestoreService!.saveUser(user);
    // Phase E (E3): register this device for push announcements.
    // Fire-and-forget — a push failure must never block sign-in.
    unawaited(PushTokenService.registerToken());
    }
  }

  AuthRemoteDataSource({
    required this.prefs,
    this.auth,
    this.firestoreService,
    this.storageClient,
    this.syncQueue,
    this.googleSignIn,
    this.firestore,
  });

  /// Returns true when the `users/{uid}` document belongs to an admin account
  /// (`role` is `'admin'`/`'super_admin'` or `admin_role` is non-empty).
  Future<bool> _isAdminAccount(String uid, UserModel? existingUser) async {
    final modelRole = existingUser?.role?.trim().toLowerCase();
    if (modelRole == 'admin' || modelRole == 'super_admin') return true;
    try {
      final fs = firestore ?? FirebaseFirestore.instance;
      final snap = await fs.collection('users').doc(uid).get();
      final data = snap.data();
      if (data == null) return false;
      final rawAdminRole = (data['admin_role'] as String?)?.trim() ?? '';
      if (rawAdminRole.isNotEmpty) return true;
      final rawRole = (data['role'] as String?)?.trim().toLowerCase() ?? '';
      return rawRole == 'admin' || rawRole == 'super_admin';
    } catch (_) {
      return false;
    }
  }

  /// Blocks admin accounts from signing into the mobile app before any local
  /// prefs or Firestore user fields are written.
  Future<void> _rejectAdminOnMobile(
    String uid,
    UserModel? existingUser, {
    bool fromGoogle = false,
  }) async {
    if (AppPlatform.isWeb) return;
    if (!await _isAdminAccount(uid, existingUser)) return;
    try {
      if (auth != null) {
        await auth!.signOut();
      } else {
        await fb.FirebaseAuth.instance.signOut();
      }
    } catch (_) {}
    if (fromGoogle) {
      try {
        await _googleSignInInstance.signOut();
        await _googleSignInInstance.disconnect();
      } catch (_) {}
    }
    throw const ServerException(message: adminMobileBlockedMessage);
  }

  Future<UserModel> signInWithGoogle() async {
    // Audit SH-C1 (Critical): this method used to start from hardcoded
    // demo fallbacks (a demo uid, a demo email, a demo name) and run
    // the real Google flow only `if (auth != null)` — with no
    // FirebaseAuth it skipped the flow entirely and still persisted
    // `_isLoggedInKey = true` and returned a UserModel for the fake
    // identity. Any credentials signed in as the demo user. The method
    // now fails closed: no FirebaseAuth, no sign-in.
    final firebaseAuth = auth;
    if (firebaseAuth == null) {
      throw const ServerException(message: 'Authentication unavailable');
    }

    late final String uid;
    late final String email;
    late final String fullName;
    try {
      // Shared instance (see _googleSignInInstance): clear any cached
      // Google session before signIn() so Android/iOS always displays
      // the account chooser instead of silently reusing the last account.
      final GoogleSignIn googleSignIn = _googleSignInInstance;
      try {
        if (await googleSignIn.isSignedIn()) {
          await googleSignIn.signOut();
        }
      } catch (_) {}
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        throw const ServerException(message: 'Google Sign-In was cancelled.');
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final fb.AuthCredential credential = fb.GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCredential =
          await firebaseAuth.signInWithCredential(credential);
      final fbUser = userCredential.user;
      if (fbUser == null) {
        throw const ServerException(message: 'Google Sign-In failed.');
      }
      uid = fbUser.uid;
      email = fbUser.email ?? '';
      fullName = fbUser.displayName ?? 'RentalHub User';
    } on fb.FirebaseAuthException catch (e) {
      throw ServerException(message: e.message ?? 'Google Sign-In failed via Firebase.');
    } on PlatformException catch (e) {
      debugPrint('Google Sign-In PlatformException: code=${e.code}, message=${e.message}, details=${e.details}');
      final msg = e.message ?? '';
      if (e.code == 'sign_in_canceled' || msg.contains('12501')) {
        throw const ServerException(message: 'Google Sign-In was cancelled.');
      } else if (msg.contains('10')) {
        throw const ServerException(
          // Audit SH-N11: the package in this message was the OLD app
          // (com.primedigit.renthub.rent_hub); the current package is
          // pk.rentalhub.rentalhub, so the advice was wrong.
          message: 'Google Sign-In configuration error (ApiException: 10). Ensure the app with package pk.rentalhub.rentalhub is running and clean installed.',
        );
      } else if (msg.contains('12500')) {
        throw const ServerException(
          message: 'Google Sign-In failed (ApiException: 12500). Please ensure Support Email is set in Firebase Console Settings.',
        );
      } else if (msg.contains('7')) {
        throw const ServerException(
          message: 'Network error during Google Sign-In. Please check your internet connection.',
        );
      }
      throw ServerException(message: 'Google Sign-In failed: ${e.message ?? e.code}');
    } catch (e) {
      if (e is ServerException) rethrow;
      throw ServerException(message: 'Google Sign-In failed: $e');
    }

    final existingUser =
        firestoreService != null ? await firestoreService!.getUser(uid) : null;
    await _rejectAdminOnMobile(uid, existingUser, fromGoogle: true);

    await prefs.setString(_emailKey, email);
    await prefs.setString(_uidKey, uid);
    if (fullName.isNotEmpty && (prefs.getString(_fullNameKey) == null || prefs.getString(_fullNameKey)!.isEmpty)) {
      await prefs.setString(_fullNameKey, fullName);
    }
    await prefs.setBool(_isLoggedInKey, true);

    // Phone-test #2: restore the Firestore role/profile into the
    // local cache BEFORE the destination is resolved, so a returning
    // user on a fresh device goes to their dashboard, not the role
    // screen. A failed/offline read leaves existingUser null and the
    // behaviour below is unchanged.
    await _restoreProfileFromRemote(existingUser);
    final existingRole = prefs.getString(_roleKey);
    final user = UserModel(
      uid: uid,
      email: email,
      fullName: prefs.getString(_fullNameKey) ?? (existingUser?.fullName.isNotEmpty == true ? existingUser!.fullName : fullName),
      phoneNumber: prefs.getString(_phoneKey) ?? existingUser?.phoneNumber ?? '',
      profilePhotoUrl: prefs.getString(_profilePhotoKey) ?? existingUser?.profilePhotoUrl,
      role: existingRole ?? existingUser?.role,
      isVerified: existingUser?.isVerified ?? false,
      // Audit SH-M5: a first-time Google sign-in used to persist
      // trustScore 5.0 — the top of the scale — before the customer
      // had done anything. The live computation owns the score (a
      // verified new customer is 3.5); the stored value is only the
      // offline fallback, so it defaults to 3.5, never 5.0.
      trustScore: existingUser?.trustScore ?? 3.5,
      totalTrips: existingUser?.totalTrips ?? 0,
      isOnboardingCompleted: isOnboardingCompleted || (existingUser?.isOnboardingCompleted ?? false),
    );

    if (firestoreService != null) {
      await firestoreService!.saveUser(user);
    // Phase E (E3): register this device for push announcements.
    // Fire-and-forget — a push failure must never block sign-in.
    unawaited(PushTokenService.registerToken());
    }
    return user;
  }

  Future<UserModel> signInWithEmail({
    required String email,
    required String password,
  }) async {
    // Audit SH-C1 (Critical): this method used to default the uid to
    // a hardcoded demo identity and check Firebase only `if
    // (auth != null)` — with no FirebaseAuth, ANY email + any
    // ≥6-character password signed in as the demo user. No
    // FirebaseAuth, no sign-in.
    if (auth == null) {
      throw const ServerException(message: 'Authentication unavailable');
    }

    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty || password.length < 6) {
      throw const ServerException(
        message: 'Invalid email or password (min 6 characters).',
      );
    }

    // Authenticate strictly against registered Firebase accounts.
    late final String uid;
    try {
      final credential = await auth!.signInWithEmailAndPassword(
        email: trimmedEmail,
        password: password,
      );
      final signedInUser = credential.user;
      if (signedInUser == null) {
        throw const ServerException(message: 'Authentication failed.');
      }
      uid = signedInUser.uid;
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        throw const ServerException(
          message: 'No registered account found with this email. Please check your email or contact support.',
        );
      } else if (e.code == 'wrong-password') {
        throw const ServerException(
          message: 'Incorrect password. Please try again.',
        );
      } else if (e.code == 'invalid-credential') {
        throw const ServerException(
          message: 'Invalid email or password. Please verify your credentials.',
        );
      } else if (e.code == 'invalid-email') {
        throw const ServerException(
          message: 'Invalid email address format.',
        );
      } else if (e.code == 'user-disabled') {
        throw const ServerException(
          message: 'This user account has been disabled.',
        );
      } else {
        throw ServerException(
          message: e.message ?? 'Firebase authentication failed.',
        );
      }
    } catch (e) {
      if (e is ServerException) rethrow;
      throw ServerException(message: 'Authentication error: $e');
    }

    final existingUser =
        firestoreService != null ? await firestoreService!.getUser(uid) : null;
    await _rejectAdminOnMobile(uid, existingUser);

    await prefs.setString(_emailKey, trimmedEmail);
    await prefs.setString(_uidKey, uid);
    await prefs.setBool(_isLoggedInKey, true);

    // Phone-test #2: restore the Firestore role/profile into the
    // local cache BEFORE the destination is resolved (see Google
    // sign-in above).
    await _restoreProfileFromRemote(existingUser);
    final existingRole = prefs.getString(_roleKey);
    final user = UserModel(
      uid: uid,
      email: trimmedEmail,
      fullName: prefs.getString(_fullNameKey) ?? existingUser?.fullName ?? '',
      phoneNumber: prefs.getString(_phoneKey) ?? existingUser?.phoneNumber ?? '',
      profilePhotoUrl: prefs.getString(_profilePhotoKey) ?? existingUser?.profilePhotoUrl,
      role: existingRole ?? existingUser?.role,
      isVerified: existingUser?.isVerified ?? false,
      // Audit SH-M5: see signInWithGoogle — the stored score is only
      // the offline fallback; it defaults to 3.5, never 5.0.
      trustScore: existingUser?.trustScore ?? 3.5,
      totalTrips: existingUser?.totalTrips ?? 0,
      isOnboardingCompleted: isOnboardingCompleted || (existingUser?.isOnboardingCompleted ?? false),
    );

    if (firestoreService != null) {
      await firestoreService!.saveUser(user);
    // Phase E (E3): register this device for push announcements.
    // Fire-and-forget — a push failure must never block sign-in.
    unawaited(PushTokenService.registerToken());
    }

    return user;
  }

  /// Enforces DOC-2 & DOC-8 single-role immutability: once a role is set,
  /// attempting to overwrite it with a different role throws RoleImmutableException.
  Future<UserModel> assignPermanentRole({
    required String role,
    required String fullName,
    required String phone,
  }) async {
    if (role != 'customer' && role != 'owner') {
      throw ServerException(message: 'Invalid role: $role');
    }
    final existingRole = prefs.getString(_roleKey);
    if (existingRole != null && existingRole != role) {
      throw RoleImmutableException(
        'Permanent role "$existingRole" is already locked for this account and cannot be changed to "$role".',
      );
    }
    await prefs.setString(_roleKey, role);
    await prefs.setString(_fullNameKey, fullName);
    await prefs.setString(_phoneKey, phone);

    if (role == 'customer') {
      await prefs.setBool(_onboardingCompletedKey, true);
    }

    // Audit SH-C1: locking a role with no signed-in user and no
    // cached uid used to file the record under a hardcoded demo
    // identity. That path now fails closed instead.
    final uid = auth?.currentUser?.uid ?? prefs.getString(_uidKey);
    if (uid == null || uid.isEmpty) {
      throw const ServerException(message: 'Authentication unavailable');
    }
    final existingUser = firestoreService != null ? await firestoreService!.getUser(uid) : null;
    final user = UserModel(
      uid: uid,
      email: prefs.getString(_emailKey) ?? existingUser?.email ?? '',
      fullName: fullName,
      phoneNumber: phone,
      profilePhotoUrl: prefs.getString(_profilePhotoKey) ?? existingUser?.profilePhotoUrl,
      role: role,
      isVerified: existingUser?.isVerified ?? false,
      // Audit SH-M5: see signInWithGoogle — 3.5, never 5.0.
      trustScore: existingUser?.trustScore ?? 3.5,
      totalTrips: existingUser?.totalTrips ?? 0,
      isOnboardingCompleted: isOnboardingCompleted,
    );

    if (firestoreService != null) {
      await firestoreService!.saveUser(user);
    // Phase E (E3): register this device for push announcements.
    // Fire-and-forget — a push failure must never block sign-in.
    unawaited(PushTokenService.registerToken());
    }

    return user;
  }

  Future<UserModel?> getCurrentUser() async {
    if (!isLoggedIn) return null;
    final role = prefs.getString(_roleKey);
    // Audit SH-C1: no demo fallback uid — with no cached uid and no
    // signed-in Firebase user there is no current user to return.
    final uid = prefs.getString(_uidKey) ?? auth?.currentUser?.uid;
    if (uid == null || uid.isEmpty) return null;

    if (firestoreService != null) {
      final remoteUser = await firestoreService!.getUser(uid);
      if (remoteUser != null) return remoteUser;
    }

    return UserModel(
      uid: uid,
      email: prefs.getString(_emailKey) ?? (auth?.currentUser?.email ?? ''),
      fullName: prefs.getString(_fullNameKey) ?? '',
      phoneNumber: prefs.getString(_phoneKey) ?? '',
      profilePhotoUrl: prefs.getString(_profilePhotoKey),
      role: role,
      isVerified: false,
      // Audit SH-M5: the offline fallback score is 3.5, never 5.0.
      trustScore: 3.5,
      totalTrips: 0,
      isOnboardingCompleted: isOnboardingCompleted,
    );
  }

  Future<void> signOut() async {
    // Remove this device's FCM token while still authenticated so logged-out
    // devices stop receiving account notifications.
    await PushTokenService.unregisterToken();

    // Check Google session BEFORE signing out of FirebaseAuth — once
    // auth.signOut() runs, auth.currentUser becomes null and its
    // providerData can no longer reveal that this was a Google login.
    var hadGoogleSession = false;
    try {
      hadGoogleSession = await _mayHaveGoogleSession();
    } catch (_) {}

    if (auth != null) {
      try {
        await auth!.signOut();
      } catch (e) {
        debugPrint('FirebaseAuth signOut error: $e');
      }
    } else {
      try {
        await fb.FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    try {
      if (hadGoogleSession) {
        await _googleSignInInstance.signOut();
        try {
          await _googleSignInInstance.disconnect();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('GoogleSignIn signOut error: $e');
    }
    await prefs.setBool(_isLoggedInKey, false);
    await prefs.setBool(_onboardingCompletedKey, false);
    await prefs.remove(_emailKey);
    await prefs.remove(_uidKey);
    await prefs.remove(_profilePhotoKey);
    await prefs.remove(_fullNameKey);
    await prefs.remove(_phoneKey);
    await prefs.remove(_roleKey);
  }
}

class RoleImmutableException implements Exception {
  final String message;
  RoleImmutableException(this.message);

  @override
  String toString() => message;
}

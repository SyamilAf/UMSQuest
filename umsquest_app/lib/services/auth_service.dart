import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/user_profile.dart';
import '../platform/google_popup_sign_in_io.dart'
    if (dart.library.js_interop) '../platform/google_popup_sign_in_web.dart';

class StudentDetailsData {
  final String displayName;
  final String studentId;
  final String faculty;
  final String password;

  const StudentDetailsData({
    required this.displayName,
    required this.studentId,
    required this.faculty,
    required this.password,
  });
}

class ExternalRegisterData {
  final String displayName;
  final String email;
  final String password;

  const ExternalRegisterData({
    required this.displayName,
    required this.email,
    required this.password,
  });
}

/// Direct Dart port of the web app's AuthContext.tsx, preserving every fix
/// made there along the way:
///   - a fresh ID token must be forced after email verification, since
///     reload() alone does not refresh the token Firestore checks
///   - the "mark registration complete" write is never faked only in local
///     state -- if it fails, the app must reflect the real, current state
///   - mid-flow status syncs are best-effort, so a transient Firestore issue
///     never blocks the student/visitor from continuing
///   - UMS student accounts and external (Campus Visitor) accounts are kept
///     strictly separate
///
/// signInWithGoogle() is intentionally stubbed for now -- see the comment on
/// that method for why, and it will be implemented in a dedicated follow-up.
class AuthService extends ChangeNotifier {
  AuthService() {
    _auth.authStateChanges().listen(_handleAuthStateChanged);
  }

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  User? _currentUser;
  UserProfile? _userProfile;
  bool _loading = true;

  User? get currentUser => _currentUser;
  UserProfile? get userProfile => _userProfile;
  bool get loading => _loading;

  // ---------------------------------------------------------------------
  // Account status set by the admin web portal
  // ---------------------------------------------------------------------
  //
  // An admin can suspend (or, later, remove) an account by setting
  // users/{uid}.accountStatus. The app enforces it in three places:
  //   1. when the app opens with a remembered session (_handleAuthStateChanged)
  //   2. right after a fresh sign-in (login / signInWithGoogle)
  //   3. live, while the app is open (_startAccountStatusWatch), so a
  //      suspension takes effect immediately rather than on next launch.
  // Firestore rules also block every write from a suspended account, so this
  // can't be bypassed by an old app version.

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _accountStatusSub;
  String? _blockedStatus;
  String? _blockedReason;

  /// 'suspended' or 'deleted' right after the app signed someone out because
  /// of their account status; null otherwise. AppRoot shows a notice for it.
  String? get blockedStatus => _blockedStatus;

  /// Optional reason the admin entered when suspending.
  String? get blockedReason => _blockedReason;

  void clearBlockedStatus() {
    _blockedStatus = null;
    _blockedReason = null;
    notifyListeners();
  }

  static bool _isBlockedStatus(String? status) => status == 'suspended' || status == 'deleted';

  Future<void> _signOutBlocked(String status, String? reason) async {
    _blockedStatus = status;
    _blockedReason = (reason != null && reason.trim().isNotEmpty) ? reason.trim() : null;
    await _stopAccountStatusWatch();
    try {
      await _auth.signOut();
    } catch (_) {
      // Local state below is cleared regardless.
    }
    _currentUser = null;
    _userProfile = null;
    notifyListeners();
  }

  /// Signs the user out (and returns true) if their account is suspended or
  /// removed. Only reads the document again in that case, to get the reason.
  Future<bool> _enforceAccountStatus(String userId, UserProfile? profile) async {
    final status = profile?.accountStatus;
    if (!_isBlockedStatus(status)) return false;

    String? reason;
    try {
      final doc = await _db.collection('users').doc(userId).get();
      reason = doc.data()?['suspensionReason'] as String?;
    } catch (_) {
      // The notice still shows, just without a reason.
    }
    await _signOutBlocked(status!, reason);
    return true;
  }

  void _startAccountStatusWatch(String userId) {
    _accountStatusSub?.cancel();
    _accountStatusSub = _db.collection('users').doc(userId).snapshots().listen(
      (snapshot) {
        final data = snapshot.data();
        final status = data?['accountStatus'] as String?;
        if (_isBlockedStatus(status) && _currentUser?.uid == userId) {
          unawaited(_signOutBlocked(status!, data?['suspensionReason'] as String?));
        }
      },
      onError: (_) {
        // Losing this listener (offline, signed out) must never crash the app.
      },
    );
  }

  Future<void> _stopAccountStatusWatch() async {
    await _accountStatusSub?.cancel();
    _accountStatusSub = null;
  }

  /// Records the time of a real sign-in for the admin portal's "Last sign-in".
  /// Best-effort: never blocks or fails a sign-in.
  Future<void> _recordSignIn(String userId) async {
    try {
      await _db.collection('users').doc(userId).set(
        {'lastSignInAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
    } catch (_) {
      // Not critical.
    }
  }

  @override
  void dispose() {
    _accountStatusSub?.cancel();
    super.dispose();
  }

  Future<UserProfile?> _getUserProfile(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    if (!doc.exists) return null;
    return UserProfile.fromMap(doc.data()!);
  }

  String _generateTemporaryPassword() {
    // The student never sees or uses this password. It only allows Firebase
    // Authentication to create the account before the student chooses a
    // password of their own.
    final random = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final suffix = List.generate(24, (_) => chars[random.nextInt(chars.length)]).join();
    return 'UMSQuest-$suffix!Aa1';
  }

  // user.reload() refreshes Firebase's local user object (so
  // user.emailVerified becomes true), but it does NOT refresh the cached ID
  // token sent with every Firestore request. That token can keep its old,
  // pre-verification claims for a while until force-refreshed. Any
  // Firestore write right after verification, while still using the stale
  // token, gets rejected as "permission-denied". Forcing a fresh token here
  // is what actually fixes that.
  Future<void> _refreshAuthToken(User user) async {
    try {
      await user.getIdToken(true);
    } catch (_) {
      // If the refresh itself fails (e.g. offline), the write that follows
      // will surface its own clear error instead of failing silently here.
    }
  }

  // A permission-denied error from Firestore almost always means the rules
  // published in the Firebase Console don't match firestore.rules (for
  // example, "update" missing for /users/{userId}, or the rules were never
  // published). Surface that clearly instead of the raw error string.
  String _explainFirestoreWriteError(Object error) {
    if (error is FirebaseException && error.code == 'permission-denied') {
      return 'Your details could not be saved because Firestore is blocking this update '
          '("Missing or insufficient permissions"). This almost always means the security '
          'rules published in the Firebase Console do not match this project\'s '
          'firestore.rules file (for example, "update" is missing for /users/{userId} or '
          '/students/{userId}, or the rules were never published). Open Firebase Console > '
          'Firestore Database > Rules, paste in the contents of firestore.rules, click '
          'Publish, then try again.';
    }
    return error.toString();
  }

  Future<void> _handleAuthStateChanged(User? user) async {
    try {
      _currentUser = user;

      if (user == null) {
        _userProfile = null;
        await _stopAccountStatusWatch();
        return;
      }

      // The verification link is completed outside the app. Always reload
      // the Firebase user when the app opens so emailVerified is fresh, and
      // force a fresh ID token so Firestore actually sees the updated claim.
      try {
        await user.reload();
        await _refreshAuthToken(user);
      } catch (_) {
        // A temporary network failure should not leave the whole app stuck
        // on the loading screen. The verification screen can retry.
      }

      UserProfile? profile;
      for (var attempt = 0; attempt < 6; attempt++) {
        try {
          profile = await _getUserProfile(user.uid);
          if (profile != null) break;
        } catch (_) {
          // Keep retrying briefly; Firestore can take a moment to become
          // readable immediately after the account is created.
        }
        await Future.delayed(const Duration(milliseconds: 300));
      }

      if (profile?.userType == UserType.student &&
          user.emailVerified &&
          profile?.registrationStatus == 'pending_email_verification') {
        try {
          final verifiedAt = FieldValue.serverTimestamp();
          await _db.collection('users').doc(user.uid).update({
            'emailVerificationStatus': 'verified',
            'registrationStatus': 'pending_details',
            'verifiedAt': verifiedAt,
          });
          await _db.collection('students').doc(user.uid).update({
            'emailVerificationStatus': 'verified',
            'registrationStatus': 'pending_details',
            'verifiedAt': verifiedAt,
          });

          profile = await _getUserProfile(user.uid);
        } catch (_) {
          // Even if a Firestore write temporarily fails, keep the local
          // session moving to the details form. A later refresh can sync it.
          profile = profile?.copyWith(
            emailVerificationStatus: 'verified',
            registrationStatus: 'pending_details',
          );
        }
      }

      // A suspended/removed account never reaches the dashboard, even with a
      // remembered session.
      if (await _enforceAccountStatus(user.uid, profile)) return;

      _userProfile = profile;
      _startAccountStatusWatch(user.uid);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> registerStudentEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (!normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      throw Exception('Please use your UMS student email ending with @iluv.ums.edu.my.');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: normalizedEmail,
      password: _generateTemporaryPassword(),
    );
    final user = credential.user!;

    // Let Firebase handle the verification page itself. We intentionally do
    // NOT redirect the verification link back into the app -- email clients
    // commonly open links in a separate context, and this keeps things
    // simple: the student just returns to the app afterward, and it polls
    // for the change.
    await user.sendEmailVerification();

    final pendingProfile = UserProfile(
      userId: user.uid,
      displayName: '',
      email: normalizedEmail,
      userType: UserType.student,
      accountStatus: 'active',
      registrationStatus: 'pending_email_verification',
      emailVerificationStatus: 'pending',
      createdAt: FieldValue.serverTimestamp(),
    );

    // Update local state immediately so the UI can show the verification
    // screen without waiting for another auth-state callback.
    _currentUser = user;
    _userProfile = pendingProfile;
    notifyListeners();

    await _db.collection('users').doc(user.uid).set(pendingProfile.toMap(), SetOptions(merge: true));

    // The users document controls the registration flow. Keep the optional
    // students document synchronized, but do not stop registration if an
    // older Firestore ruleset/document state prevents this write.
    try {
      await _db.collection('students').doc(user.uid).set({
        'userId': user.uid,
        'studentEmail': normalizedEmail,
        'emailVerificationStatus': 'pending',
        'registrationStatus': 'pending_email_verification',
        'verifiedAt': null,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // The students document can be synchronized later. It is not
      // required to continue this flow.
    }
  }

  Future<void> completeStudentRegistration(StudentDetailsData data) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Your registration session has expired. Please start registration again.');
    }

    await user.reload();

    if (!user.emailVerified) {
      throw Exception('Please verify your UMS student email before completing registration.');
    }

    // reload() refreshes user.emailVerified locally, but the cached ID
    // token sent with Firestore requests can still carry the
    // pre-verification claim. Force a fresh token now so the writes below
    // aren't rejected with "Missing or insufficient permissions."
    await _refreshAuthToken(user);

    if (data.password.length < 6) {
      throw Exception('Password must be at least 6 characters.');
    }

    await user.updatePassword(data.password);
    await user.updateDisplayName(data.displayName.trim());

    // Changing the password/profile can also invalidate the previously
    // fetched token. Refresh once more right before the Firestore writes.
    await _refreshAuthToken(user);

    final verifiedAt = FieldValue.serverTimestamp();

    // The users document is the source of truth for routing. Use merge so
    // registration can finish even if an older/partial document exists.
    // This write is intentionally NOT swallowed on failure -- unlike the
    // best-effort syncs elsewhere, this is the actual persistence step for
    // the student's account, so a failure here needs to reach the student
    // with a clear, actionable explanation.
    try {
      await _db.collection('users').doc(user.uid).set({
        'userId': user.uid,
        'displayName': data.displayName.trim(),
        'email': user.email ?? '',
        'userType': 'student',
        'accountStatus': 'active',
        'studentId': data.studentId.trim(),
        'faculty': data.faculty,
        'emailVerificationStatus': 'verified',
        'registrationStatus': 'complete',
        'verifiedAt': verifiedAt,
      }, SetOptions(merge: true));
    } catch (error) {
      throw Exception(_explainFirestoreWriteError(error));
    }

    // Keep the students collection in sync, but do not let a missing/older
    // student document prevent the actual registration from completing.
    try {
      await _db.collection('students').doc(user.uid).set({
        'userId': user.uid,
        'studentEmail': user.email ?? '',
        'displayName': data.displayName.trim(),
        'studentId': data.studentId.trim(),
        'faculty': data.faculty,
        'emailVerificationStatus': 'verified',
        'registrationStatus': 'complete',
        'verifiedAt': verifiedAt,
      }, SetOptions(merge: true));
    } catch (_) {
      // The users record is enough for the current app flow.
    }

    _currentUser = user;
    _userProfile = UserProfile(
      userId: user.uid,
      displayName: data.displayName.trim(),
      email: user.email ?? '',
      userType: UserType.student,
      accountStatus: 'active',
      studentId: data.studentId.trim(),
      faculty: data.faculty,
      emailVerificationStatus: 'verified',
      registrationStatus: 'complete',
      verifiedAt: verifiedAt,
    );
    notifyListeners();
  }

  Future<void> registerExternal(ExternalRegisterData data) async {
    final normalizedEmail = data.email.trim().toLowerCase();

    // Keeps the external and student flows from ever colliding on the same
    // account.
    if (normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      throw Exception('This is a UMS student email. Please register using the UMS Student option instead.');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: normalizedEmail,
      password: data.password,
    );
    final user = credential.user!;

    await user.updateDisplayName(data.displayName.trim());
    await user.sendEmailVerification();

    final pendingProfile = UserProfile(
      userId: user.uid,
      displayName: data.displayName.trim(),
      email: normalizedEmail,
      userType: UserType.external,
      accountStatus: 'active',
      registrationStatus: 'pending_email_verification',
      emailVerificationStatus: 'pending',
      createdAt: FieldValue.serverTimestamp(),
    );

    _currentUser = user;
    _userProfile = pendingProfile;
    notifyListeners();

    await _db.collection('users').doc(user.uid).set(pendingProfile.toMap(), SetOptions(merge: true));
  }

  Future<void> resendStudentVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('No active registration session found. Please start again.');
    }
    await user.sendEmailVerification();
  }

  Future<bool> refreshStudentVerificationStatus() async {
    final user = _auth.currentUser;
    if (user == null) return false;

    await user.reload();
    final refreshedUser = _auth.currentUser!;

    // user.emailVerified reflects Firebase Auth's server-side account state
    // directly -- it does not depend on Firestore at all, so it can never
    // be blocked by a Firestore security-rules problem. This is the source
    // of truth for whether the student may move on to the details form.
    final isVerified = refreshedUser.emailVerified;
    _currentUser = refreshedUser;

    if (!isVerified) {
      notifyListeners();
      return false;
    }

    await _refreshAuthToken(refreshedUser);

    // Everything from here on is a best-effort sync into Firestore. If it
    // fails (for example because Firestore rules reject the write), the
    // student should still be able to continue to the details form --
    // completeStudentRegistration will attempt the full write again at the
    // end of registration anyway.
    try {
      final latestProfile = await _getUserProfile(refreshedUser.uid);

      if (latestProfile?.userType == UserType.student) {
        final verifiedAt = FieldValue.serverTimestamp();
        final registrationStatus =
            latestProfile!.registrationStatus == 'complete' ? 'complete' : 'pending_details';

        await _db.collection('users').doc(refreshedUser.uid).set({
          'emailVerificationStatus': 'verified',
          'registrationStatus': registrationStatus,
          'verifiedAt': verifiedAt,
        }, SetOptions(merge: true));

        try {
          await _db.collection('students').doc(refreshedUser.uid).set({
            'userId': refreshedUser.uid,
            'studentEmail': refreshedUser.email ?? latestProfile.email,
            'emailVerificationStatus': 'verified',
            'registrationStatus': registrationStatus,
            'verifiedAt': verifiedAt,
          }, SetOptions(merge: true));
        } catch (_) {
          // The users document remains authoritative for the current flow.
        }

        _userProfile = await _getUserProfile(refreshedUser.uid) ??
            latestProfile.copyWith(
              emailVerificationStatus: 'verified',
              registrationStatus: registrationStatus,
            );
      } else if (latestProfile != null) {
        _userProfile = latestProfile;
      }
    } catch (error) {
      debugPrint('Could not sync verification status to Firestore yet. Continuing anyway: $error');

      // Fall back to updating whatever profile is already in local state so
      // the UI can still move forward even though Firestore rejected the
      // write. completeStudentRegistration will try to persist this for real.
      final current = _userProfile;
      if (current != null) {
        _userProfile = current.copyWith(
          emailVerificationStatus: 'verified',
          registrationStatus: current.registrationStatus == 'complete' ? 'complete' : 'pending_details',
        );
      }
    }

    notifyListeners();
    return true;
  }

  Future<void> resendExternalVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('No active registration session found. Please start again.');
    }
    await user.sendEmailVerification();
  }

  Future<bool> refreshExternalVerificationStatus() async {
    final user = _auth.currentUser;
    if (user == null) return false;

    await user.reload();
    final refreshedUser = _auth.currentUser!;

    // Same principle as the student flow: emailVerified comes straight from
    // Firebase Auth and cannot be blocked by a Firestore rules problem, so
    // it is the source of truth for whether the visitor may continue.
    final isVerified = refreshedUser.emailVerified;
    _currentUser = refreshedUser;

    if (!isVerified) {
      notifyListeners();
      return false;
    }

    await _refreshAuthToken(refreshedUser);

    final latestProfile = await _getUserProfile(refreshedUser.uid);

    if (latestProfile?.userType == UserType.external && latestProfile?.registrationStatus != 'complete') {
      final verifiedAt = FieldValue.serverTimestamp();

      // Unlike the mid-flow status syncs elsewhere, this write is NOT
      // best-effort: it is the actual persistence step that marks
      // registration complete. Faking "complete" only in local state here
      // (without it landing in Firestore) is exactly what would cause
      // visitors to be sent back to the verification screen the next time
      // they signed in -- routing always re-derives from the real Firestore
      // document, not from whatever the UI last displayed.
      try {
        await _db.collection('users').doc(refreshedUser.uid).set({
          'emailVerificationStatus': 'verified',
          'registrationStatus': 'complete',
          'verifiedAt': verifiedAt,
        }, SetOptions(merge: true));
      } catch (error) {
        throw Exception(_explainFirestoreWriteError(error));
      }

      _userProfile = await _getUserProfile(refreshedUser.uid) ??
          latestProfile!.copyWith(
            emailVerificationStatus: 'verified',
            registrationStatus: 'complete',
          );
    } else if (latestProfile != null) {
      _userProfile = latestProfile;
    }

    notifyListeners();
    return true;
  }

  Future<void> resetPassword(String email) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (normalizedEmail.isEmpty) {
      throw Exception('Please enter your email address.');
    }

    try {
      await _auth.sendPasswordResetEmail(email: normalizedEmail);
    } on FirebaseAuthException catch (error) {
      switch (error.code) {
        case 'invalid-email':
          throw Exception('That does not look like a valid email address.');
        case 'user-not-found':
          throw Exception('No UMSQuest account was found for that email address.');
        case 'too-many-requests':
          throw Exception('Too many attempts. Please wait a few minutes before trying again.');
        default:
          throw Exception(error.message ?? 'Unable to send the password reset email.');
      }
    }
  }

  /// Android/iOS Google Sign-In with google_sign_in v7. Returns null when
  /// the visitor cancels the account picker.
  Future<UserCredential?> _signInWithGoogleOnDevice() async {
    late final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        // The visitor cancelled the picker themselves; nothing to report.
        return null;
      }
      throw Exception(_explainGoogleSignInError(error));
    }

    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw Exception('Unable to sign in with Google: no ID token was returned.');
    }

    final credential = GoogleAuthProvider.credential(idToken: idToken);

    try {
      return await _auth.signInWithCredential(credential);
    } catch (error) {
      throw Exception(_explainGoogleSignInError(error));
    }
  }

  // Google Sign-In failures are almost always one of a handful of
  // well-known cases. Surface something the visitor can actually act on
  // instead of the raw exception.
  String _explainGoogleSignInError(Object error) {
    if (error is GoogleSignInException) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return 'Sign-in was cancelled.';
      }
      return error.description ?? 'Unable to sign in with Google. Please try again.';
    }

    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'account-exists-with-different-credential':
          return 'An account already exists with this email using a different sign-in method. '
              'Please sign in with your email and password instead.';
        case 'network-request-failed':
          return 'Network error while contacting Google. Please check your connection and try again.';
        default:
          return error.message ?? 'Unable to sign in with Google. Please try again.';
      }
    }

    return error.toString();
  }

  /// Google Sign-In is an external-user (Campus Visitor) method only, kept
  /// separate from the UMS student flow -- mirrors signInWithGoogle() from
  /// the website's AuthContext.tsx, adapted for google_sign_in's v7 mobile
  /// API (GoogleSignIn.instance.authenticate() instead of a web popup).
  /// On the web, Firebase Auth's own popup is used instead (see
  /// lib/platform/google_popup_sign_in_web.dart); everything after sign-in
  /// is shared.
  Future<void> signInWithGoogle() async {
    final UserCredential? userCredential;
    if (kIsWeb) {
      try {
        userCredential = await signInWithGooglePopup(_auth);
      } catch (error) {
        throw Exception(_explainGoogleSignInError(error));
      }
    } else {
      userCredential = await _signInWithGoogleOnDevice();
    }
    // The visitor cancelled the picker/popup themselves; nothing to report.
    if (userCredential == null) return;

    final user = userCredential.user!;
    final normalizedEmail = (user.email ?? '').trim().toLowerCase();

    // Keeps this strictly separate from the UMS student flow, even if a
    // UMS email somehow signs in with Google.
    if (normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      await _auth.signOut();
      throw Exception('This is a UMS student email. Please register or sign in using the UMS Student option instead.');
    }

    var profile = await _getUserProfile(user.uid);

    if (profile != null && profile.userType != UserType.external) {
      await _auth.signOut();
      throw Exception('This account is not registered as a Campus Visitor.');
    }

    if (await _enforceAccountStatus(user.uid, profile)) return;

    if (profile == null) {
      // First time this Google account has signed in. Google has already
      // verified the email address itself, so the visitor account is
      // complete immediately -- no separate verification screen is needed.
      final newProfile = UserProfile(
        userId: user.uid,
        displayName: user.displayName ?? '',
        email: normalizedEmail,
        userType: UserType.external,
        accountStatus: 'active',
        registrationStatus: 'complete',
        emailVerificationStatus: 'verified',
        createdAt: FieldValue.serverTimestamp(),
        verifiedAt: FieldValue.serverTimestamp(),
      );

      try {
        await _db.collection('users').doc(user.uid).set(newProfile.toMap(), SetOptions(merge: true));
        profile = await _getUserProfile(user.uid);
      } catch (error) {
        debugPrint('Could not save the Google sign-in profile immediately. It will be retried on next sign-in: $error');
        profile = newProfile;
      }
    }

    unawaited(_recordSignIn(user.uid));

    _currentUser = user;
    _userProfile = profile;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final normalizedEmail = email.trim().toLowerCase();
    final credential = await _auth.signInWithEmailAndPassword(
      email: normalizedEmail,
      password: password,
    );
    final user = credential.user!;
    final profile = await _getUserProfile(user.uid);

    // Suspended/removed: sign straight back out; AppRoot shows the notice.
    if (await _enforceAccountStatus(user.uid, profile)) return;
    if (profile != null) unawaited(_recordSignIn(user.uid));

    if (profile?.userType == UserType.student &&
        user.emailVerified &&
        profile?.registrationStatus == 'pending_email_verification') {
      await _refreshAuthToken(user);
      final verifiedAt = FieldValue.serverTimestamp();
      final registrationStatus = profile!.registrationStatus == 'complete' ? 'complete' : 'pending_details';

      try {
        await _db.collection('users').doc(user.uid).set({
          'emailVerificationStatus': 'verified',
          'registrationStatus': registrationStatus,
          'verifiedAt': verifiedAt,
        }, SetOptions(merge: true));

        try {
          await _db.collection('students').doc(user.uid).set({
            'emailVerificationStatus': 'verified',
            'registrationStatus': registrationStatus,
            'verifiedAt': verifiedAt,
          }, SetOptions(merge: true));
        } catch (_) {
          // Do not block the student from finishing registration if the
          // optional students document cannot currently be written.
        }

        _currentUser = user;
        _userProfile = await _getUserProfile(user.uid) ??
            profile.copyWith(emailVerificationStatus: 'verified', registrationStatus: registrationStatus);
      } catch (error) {
        // Sign-in itself already succeeded. Don't fail the whole login just
        // because syncing the verified status to Firestore was rejected --
        // fall back to local state so the student can still continue.
        debugPrint('Could not sync verification status to Firestore during login: $error');
        _currentUser = user;
        _userProfile = profile.copyWith(emailVerificationStatus: 'verified', registrationStatus: registrationStatus);
      }

      notifyListeners();
      return;
    }

    if (profile?.userType == UserType.external &&
        user.emailVerified &&
        profile?.registrationStatus != 'complete') {
      await _refreshAuthToken(user);
      final verifiedAt = FieldValue.serverTimestamp();

      try {
        await _db.collection('users').doc(user.uid).set({
          'emailVerificationStatus': 'verified',
          'registrationStatus': 'complete',
          'verifiedAt': verifiedAt,
        }, SetOptions(merge: true));

        _currentUser = user;
        _userProfile = await _getUserProfile(user.uid) ??
            profile!.copyWith(emailVerificationStatus: 'verified', registrationStatus: 'complete');
      } catch (error) {
        // Sign-in itself already succeeded, so don't fail the whole login.
        // But do NOT fake "complete" in local state either: routing always
        // re-derives from the real Firestore document on the next load, so
        // pretending this succeeded would just cause the account to
        // silently revert to the verification screen next time. Sign them
        // in with the real (still pending) profile instead -- the
        // verification screen's own retry can finish the job.
        debugPrint('Could not sync verification status to Firestore during login: $error');
        _currentUser = user;
        _userProfile = profile;
      }

      notifyListeners();
      return;
    }

    _currentUser = user;
    _userProfile = profile;
    notifyListeners();
  }

  /// Updates this user's editable identity fields (display name, bio,
  /// photo) -- used by EditProfileScreen. Keeps Firebase Auth's own
  /// displayName in sync too, since other parts of the app (and Firebase
  /// itself) read from either depending on context.
  Future<void> updateProfile({
    String? displayName,
    String? bio,
    String? photoBase64,
    String? profileVisibility,
  }) async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null || profile == null) {
      throw Exception('You need to be signed in to update your profile.');
    }

    if (displayName != null && displayName.trim().isEmpty) {
      throw Exception('Display name cannot be empty.');
    }

    final trimmedName = displayName?.trim();

    if (trimmedName != null && trimmedName != profile.displayName) {
      await user.updateDisplayName(trimmedName);
    }

    final updates = <String, dynamic>{
      if (trimmedName != null) 'displayName': trimmedName,
      if (bio != null) 'bio': bio,
      if (photoBase64 != null) 'photoBase64': photoBase64,
      if (profileVisibility != null) 'profileVisibility': profileVisibility,
    };

    try {
      await _db.collection('users').doc(user.uid).set(updates, SetOptions(merge: true));
    } catch (error) {
      throw Exception(_explainFirestoreWriteError(error));
    }

    // Best-effort mirror to students, same principle as everywhere else
    // this collection is touched -- not required for the update to count.
    if (profile.userType == UserType.student) {
      try {
        await _db.collection('students').doc(user.uid).set(updates, SetOptions(merge: true));
      } catch (_) {
        // Not critical.
      }
    }

    _userProfile = profile.copyWith(
      displayName: trimmedName,
      bio: bio,
      photoBase64: photoBase64,
      profileVisibility: profileVisibility,
    );
    notifyListeners();
  }

  /// Wears a claimed Profile Frame reward (or takes it off with null).
  /// Saved on the profile and mirrored to the leaderboard entry, so other
  /// players see it too.
  Future<void> setEquippedFrame(String? rewardId) async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null || profile == null) {
      throw Exception('You need to be signed in to do this.');
    }

    try {
      await _db.collection('users').doc(user.uid).set(
        {'equippedFrameId': rewardId ?? FieldValue.delete()},
        SetOptions(merge: true),
      );
    } catch (error) {
      throw Exception(_explainFirestoreWriteError(error));
    }

    // Only updates an existing entry -- the dashboard creates it with the
    // player's full stats.
    try {
      await _db.collection('leaderboardEntries').doc(user.uid).update({'frameId': rewardId ?? FieldValue.delete()});
    } catch (_) {
      // Not critical: the next dashboard sync writes it.
    }

    _userProfile = rewardId == null ? profile.copyWith(clearEquippedFrame: true) : profile.copyWith(equippedFrameId: rewardId);
    notifyListeners();
  }

  /// Saves which App Theme reward the player uses (null = standard
  /// colours), so it follows them to other devices. ThemeService applies it.
  Future<void> setActiveTheme(String? rewardId) async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null || profile == null) {
      throw Exception('You need to be signed in to do this.');
    }

    try {
      await _db.collection('users').doc(user.uid).set(
        {'activeThemeId': rewardId ?? FieldValue.delete()},
        SetOptions(merge: true),
      );
    } catch (error) {
      throw Exception(_explainFirestoreWriteError(error));
    }

    _userProfile = rewardId == null ? profile.copyWith(clearActiveTheme: true) : profile.copyWith(activeThemeId: rewardId);
    notifyListeners();
  }

  /// Verifies the CURRENT password is correct, via Firebase's standard
  /// re-authentication call -- there's no separate "just check this"
  /// endpoint, so re-authenticating IS the verification. Throws if it's
  /// wrong; succeeds silently (and keeps the session "recent enough" for
  /// the sensitive updatePassword() call that follows) if correct.
  Future<void> reauthenticateWithPassword(String currentPassword) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('You need to be signed in to do this.');
    }

    try {
      final credential = EmailAuthProvider.credential(email: user.email!, password: currentPassword);
      await user.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      // Different SDK versions have used different codes for "that
      // password is wrong" over time (wrong-password vs the newer, more
      // generic invalid-credential) -- treat both the same way here
      // rather than assuming one specific code.
      switch (error.code) {
        case 'wrong-password':
        case 'invalid-credential':
          throw Exception('Your current password is incorrect.');
        case 'too-many-requests':
          throw Exception('Too many attempts. Please wait a few minutes before trying again.');
        default:
          throw Exception(error.message ?? 'Could not verify your current password.');
      }
    }
  }

  /// Sets a new password. Relies on the user having just re-authenticated
  /// (see reauthenticateWithPassword) -- Firebase requires a "recent"
  /// login for this sensitive an operation, which re-authenticating
  /// satisfies.
  Future<void> updatePassword(String newPassword) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('You need to be signed in to change your password.');
    }
    if (newPassword.length < 6) {
      throw Exception('New password must be at least 6 characters.');
    }

    try {
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (error) {
      throw Exception(error.message ?? 'Could not update your password.');
    }
  }

  Future<void> logout() async {
    await _stopAccountStatusWatch();
    await _auth.signOut();
    _currentUser = null;
    _userProfile = null;
    notifyListeners();
  }
}

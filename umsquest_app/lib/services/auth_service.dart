import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import '../utils/photo_metadata.dart';
import 'leaderboard_service.dart';
import 'profile_banner_service.dart';
import '../models/localized_text.dart';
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

/// What happened after a Google sign-in attempt.
enum GoogleAuthOutcome {
  /// The popup/picker was closed, or the account was blocked (AppRoot shows
  /// that notice).
  cancelled,

  /// Signed in (and, on the register flow, a new visitor profile created).
  signedIn,

  /// Register flow only: this Google account already has a UMSQuest
  /// profile. Still signed in, waiting for confirmExistingGoogleAccount()
  /// or cancelExistingGoogleAccount().
  alreadyRegistered,

  /// Sign-in flow only: signed in, but users/{uid} doesn't exist yet.
  /// AppRoot shows the "finish setting up" account type screen.
  needsAccountSetup,

  /// Not signed in: this email already has a UMSQuest password account and
  /// Firebase won't merge Google into it on its own. The screen asks for
  /// the password, then calls linkPendingGoogleWithPassword().
  needsPasswordToLink,
}

/// Thrown inside AuthService when Google sign-in hits
/// account-exists-with-different-credential.
class _GoogleLinkNeeded implements Exception {
  const _GoogleLinkNeeded(this.credential, this.email);

  final AuthCredential? credential;
  final String? email;
}

class GoogleAuthResult {
  const GoogleAuthResult(this.outcome, {this.existingType, this.email});

  final GoogleAuthOutcome outcome;
  final UserType? existingType;
  final String? email;
}

/// What happened when a guest tried to save their account.
enum GuestSaveOutcome {
  /// Linked: same uid, all progress kept.
  saved,

  /// The Google picker/popup was closed.
  cancelled,

  /// That Google account or email already has a UMSQuest account. Guest
  /// progress can't be merged into it; the user may switch to it instead.
  alreadyExists,
}

class GuestSaveResult {
  const GuestSaveResult(this.outcome, {this.email, this.viaGoogle = false});

  final GuestSaveOutcome outcome;
  final String? email;

  /// The conflict came from Google (not the email form).
  final bool viaGoogle;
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
  // Verification emails (Campus Visitor email/password accounts)
  // ---------------------------------------------------------------------
  //
  // Visitors don't need a verified email to play: the email is sent, they
  // go straight in, and the dashboard shows a "Verify your email" banner
  // until they do. UMS students still must verify (unchanged).

  /// Minimum time between two verification emails, shared by the verify
  /// screen and the dashboard banner.
  static const verificationEmailCooldown = Duration(seconds: 60);

  DateTime? _verificationEmailSentAt;
  bool _visitorVerifyPromptPending = false;
  bool _verifyBannerDismissed = false;
  String? _pendingNewEmail;
  String? _authNotice;

  // ---------------------------------------------------------------------
  // Routing holds and unfinished accounts
  // ---------------------------------------------------------------------

  bool _holdRouting = false;
  bool _profileMissing = false;
  UserProfile? _pendingGoogleProfile;
  AuthCredential? _pendingLinkCredential;
  String? _pendingLinkEmail;
  bool _guestSetupInProgress = false;
  String? _guestConflictEmail;
  String? _guestConflictPassword;

  /// Playing as a guest (Firebase Anonymous Auth, not saved yet). Read from
  /// Firebase Auth itself, so it turns false the moment the account is
  /// linked, even before the profile is updated.
  bool get isGuest => _currentUser?.isAnonymous ?? false;
  (String, String)? _accountNotice;

  /// A one-off (title, message) about how this account signs in, shown as
  /// a dialog once the dashboard is open (for example "Google replaced your
  /// unverified password" or "Google is now connected").
  (String, String)? get accountNotice => _accountNotice;

  void clearAccountNotice() {
    if (_accountNotice == null) return;
    _accountNotice = null;
    notifyListeners();
  }

  /// True while a sign-in is waiting for the user to decide something (the
  /// "already has an account" dialog). AppRoot keeps showing the current
  /// auth screen instead of jumping to the dashboard underneath the dialog.
  bool get holdRouting => _holdRouting;

  /// Signed in, but users/{uid} was confirmed not to exist (a new Google
  /// account on the sign-in screen, or a registration that stopped half
  /// way). AppRoot sends them to the account type screen to finish setup.
  /// UMS student emails are excluded: their own registration flow resumes.
  bool get needsAccountSetup {
    final user = _currentUser;
    return user != null &&
        !user.isAnonymous &&
        _userProfile == null &&
        _profileMissing &&
        !(user.email?.toLowerCase().endsWith('@iluv.ums.edu.my') ?? false);
  }

  /// When the last verification email was requested (starts the cooldown).
  DateTime? get verificationEmailSentAt => _verificationEmailSentAt;

  /// True right after a visitor registers with email/password, so AppRoot
  /// shows the "Check your email" screen once before the dashboard. Only
  /// kept in memory: on the next app open they go straight to the dashboard.
  bool get showVisitorVerifyPrompt => _visitorVerifyPromptPending;

  /// A new address the visitor asked to switch to ("Use a different
  /// email"). Firebase only changes the account's email once they open the
  /// link sent there.
  String? get pendingNewEmail => _pendingNewEmail;

  /// A one-off message for the sign-in screen (for example, after the
  /// session ended because the email address was changed).
  String? get authNotice => _authNotice;

  void clearAuthNotice() {
    if (_authNotice == null) return;
    _authNotice = null;
    notifyListeners();
  }

  /// A Campus Visitor signed in with an email address Firebase hasn't
  /// verified yet. Google accounts are always verified, so this only ever
  /// applies to email/password visitors.
  bool get needsVisitorEmailVerification {
    final user = _currentUser;
    return user != null &&
        user.email != null &&
        !user.emailVerified &&
        _userProfile?.userType == UserType.external;
  }

  /// The dashboard banner was closed for this session. It comes back the
  /// next time the app opens, as a gentle reminder.
  bool get verifyBannerDismissed => _verifyBannerDismissed;

  void dismissVerifyBanner() {
    _verifyBannerDismissed = true;
    notifyListeners();
  }

  /// Debug builds only: prints the real FirebaseAuthException code so a
  /// failure is never hidden behind a friendly message.
  void _logAuthError(String operation, Object error) {
    if (!kDebugMode) return;
    if (error is FirebaseAuthException) {
      debugPrint('[AuthService] $operation failed: code=${error.code} message=${error.message}');
    } else {
      debugPrint('[AuthService] $operation failed: $error');
    }
  }

  String _explainVerificationEmailError(FirebaseAuthException error) {
    switch (error.code) {
      case 'too-many-requests':
        return tr('Too many verification emails were requested for this account. '
            'Please wait a few minutes, then tap Resend.', 'Terlalu banyak e-mel pengesahan telah diminta untuk akaun ini. Sila tunggu beberapa minit, kemudian ketik Hantar Semula.');
      case 'network-request-failed':
        return tr('No internet connection, so the verification email was not sent. '
            'Check your connection, then tap Resend.', 'Tiada sambungan internet, jadi e-mel pengesahan tidak dihantar. Semak sambungan anda, kemudian ketik Hantar Semula.');
      case 'user-token-expired':
      case 'invalid-user-token':
      case 'user-not-found':
      case 'user-disabled':
      case 'requires-recent-login':
        return tr('Your sign-in session has expired, so the verification email was not sent. '
            'Please sign in again, then tap Resend.', 'Sesi log masuk anda telah tamat, jadi e-mel pengesahan tidak dihantar. Sila log masuk semula, kemudian ketik Hantar Semula.');
      default:
        return tr('The verification email could not be sent (${error.code}). '
            'Please tap Resend in a minute.', 'E-mel pengesahan tidak dapat dihantar (${error.code}). Sila ketik Hantar Semula sebentar lagi.');
    }
  }

  /// Sets the Firebase display name first (so Firebase's default email
  /// greets them by name instead of "Hello ,"), reloads the user so the
  /// name is on the account, then asks Firebase to send the verification
  /// email. Throws an Exception with a clear message if Firebase refuses.
  Future<void> _sendVerificationEmail(User user, {String? displayName}) async {
    final name = displayName?.trim() ?? '';
    if (name.isNotEmpty && user.displayName != name) {
      try {
        await user.updateDisplayName(name);
        await user.reload();
      } catch (error) {
        // Not worth blocking the email over: it just greets without a name.
        _logAuthError('updateDisplayName before verification email', error);
      }
    }

    final target = _auth.currentUser ?? user;
    try {
      await _sendVerificationWithContinueUrl(target);
      _verificationEmailSentAt = DateTime.now();
      if (kDebugMode) {
        debugPrint('[AuthService] Firebase accepted the verification email for '
            '${target.email} (uid ${target.uid}, displayName "${target.displayName ?? ''}").');
      }
    } on FirebaseAuthException catch (error) {
      _logAuthError('sendEmailVerification', error);
      // Firebase is already throttling: start the cooldown so the button
      // doesn't invite more rejected attempts.
      if (error.code == 'too-many-requests') _verificationEmailSentAt = DateTime.now();
      throw Exception(_explainVerificationEmailError(error));
    } catch (error) {
      _logAuthError('sendEmailVerification', error);
      throw Exception(tr('The verification email could not be sent. Please tap Resend in a minute.', 'E-mel pengesahan tidak dapat dihantar. Sila ketik Hantar Semula sebentar lagi.'));
    }
  }

  /// Where Firebase's "email verified" page sends people when they tap
  /// Continue. Web only: on Android the link opens in the browser, and a
  /// Continue button there would open the website instead of the app (and
  /// opening the app itself needs App Links in android/). Android users
  /// just switch back to the app, which checks again when it resumes.
  static const _webContinueUrl = 'https://umsquest.web.app/play/';

  Future<void> _sendVerificationWithContinueUrl(User user) async {
    if (!kIsWeb) {
      await user.sendEmailVerification();
      return;
    }
    try {
      await user.sendEmailVerification(ActionCodeSettings(url: _webContinueUrl));
    } on FirebaseAuthException catch (error) {
      // If umsquest.web.app is ever missing from Authentication > Settings >
      // Authorized domains, still send the email, just without Continue.
      const continueUrlErrors = {'unauthorized-continue-uri', 'invalid-continue-uri', 'unauthorized-domain'};
      if (!continueUrlErrors.contains(error.code)) rethrow;
      _logAuthError('sendEmailVerification with continue URL (retrying without it)', error);
      await user.sendEmailVerification();
    }
  }

  int get _verificationCooldownSecondsLeft {
    final sentAt = _verificationEmailSentAt;
    if (sentAt == null) return 0;
    final left = verificationEmailCooldown - DateTime.now().difference(sentAt);
    return left.isNegative ? 0 : left.inSeconds + 1;
  }

  void _resetVerificationState() {
    _holdRouting = false;
    _profileMissing = false;
    _pendingGoogleProfile = null;
    _pendingLinkCredential = null;
    _pendingLinkEmail = null;
    _guestConflictEmail = null;
    _guestConflictPassword = null;
    _accountNotice = null;
    _verificationEmailSentAt = null;
    _visitorVerifyPromptPending = false;
    _verifyBannerDismissed = false;
    _pendingNewEmail = null;
  }

  /// Ends a session Firebase no longer accepts (for example after the
  /// visitor confirmed a new email address, which revokes the old session)
  /// and leaves a message for the sign-in screen.
  Future<void> _signOutWithNotice(String notice) async {
    await _stopAccountStatusWatch();
    try {
      await _auth.signOut();
    } catch (_) {
      // Local state below is cleared regardless.
    }
    _resetVerificationState();
    _currentUser = null;
    _userProfile = null;
    _authNotice = notice;
    notifyListeners();
  }

  static bool _isSessionGoneError(FirebaseAuthException error) => const {
        'user-token-expired',
        'invalid-user-token',
        'user-not-found',
        'user-disabled',
      }.contains(error.code);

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
    _resetVerificationState();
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

  /// Guests stay signed in, so they never get a new "Last sign-in". Instead,
  /// once a day when a guest opens the app, record lastActiveAt so the admin
  /// portal's "Clear inactive guests" doesn't remove someone still playing.
  /// Best-effort, like _recordSignIn.
  Future<void> _recordGuestActivity(String userId) async {
    try {
      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      final key = 'guestActiveDay_$userId';
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(key) == today) return;
      await _db.collection('users').doc(userId).set(
        {'lastActiveAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
      await prefs.setString(key, today);
    } catch (_) {
      // Not critical.
    }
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
      return tr('Your details could not be saved because Firestore is blocking this update '
          '("Missing or insufficient permissions"). This almost always means the security '
          'rules published in the Firebase Console do not match this project\'s '
          'firestore.rules file (for example, "update" is missing for /users/{userId} or '
          '/students/{userId}, or the rules were never published). Open Firebase Console > '
          'Firestore Database > Rules, paste in the contents of firestore.rules, click '
          'Publish, then try again.', 'Butiran anda tidak dapat disimpan kerana Firestore menyekat kemas kini ini ("Missing or insufficient permissions"). Biasanya ini bermakna peraturan keselamatan yang diterbitkan dalam Firebase Console tidak sepadan dengan fail firestore.rules projek ini. Buka Firebase Console > Firestore Database > Rules, tampal kandungan firestore.rules, klik Publish, kemudian cuba lagi.');
    }
    return error.toString();
  }

  Future<void> _handleAuthStateChanged(User? user) async {
    try {
      _currentUser = user;

      if (user == null) {
        _userProfile = null;
        _resetVerificationState();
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
      // Only a successful read that found no document counts as "missing";
      // a network error must never send someone to account setup.
      var confirmedMissing = false;
      for (var attempt = 0; attempt < 6; attempt++) {
        try {
          profile = await _getUserProfile(user.uid);
          if (profile != null) break;
          confirmedMissing = true;
        } catch (_) {
          confirmedMissing = false;
          // Keep retrying briefly; Firestore can take a moment to become
          // readable immediately after the account is created.
        }
        await Future.delayed(const Duration(milliseconds: 300));
      }

      // This listener runs at the same time as the registration methods.
      // If the profile wasn't readable yet but a registration method has
      // already put this user's profile in local state, keep that one
      // instead of overwriting it with null.
      if (profile == null && _userProfile?.userId == user.uid) {
        profile = _userProfile;
      }

      // A guest whose profile is gone (removed by an admin): their progress
      // can't come back, so end the session instead of a broken dashboard.
      if (user.isAnonymous && profile == null && confirmedMissing && !_guestSetupInProgress) {
        await _signOutWithNotice(tr('Your guest session has ended. You can start a new one with Play as Guest, '
            'or create an account to keep your progress.', 'Sesi tetamu anda telah tamat. Anda boleh memulakan sesi baharu dengan Main sebagai Tetamu, atau buat akaun untuk menyimpan kemajuan anda.'));
        return;
      }

      // A guest who linked an account, but the profile update didn't land
      // at the time: finish it now.
      if (profile != null && profile.isGuest && !user.isAnonymous) {
        profile = await _finishGuestConversion(user, profile, verified: user.emailVerified);
      }

      // A visitor who verified (or changed) their email outside the app:
      // record it on their profile. Best-effort; the banner itself reads
      // Firebase Auth directly.
      if (profile?.userType == UserType.external) {
        profile = await _syncVisitorEmailFields(user, profile!);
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
      _profileMissing = profile == null && confirmedMissing;
      _startAccountStatusWatch(user.uid);
      if (user.isAnonymous && profile != null && profile.isGuest) {
        unawaited(_recordGuestActivity(user.uid));
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Starts UMS student registration: creates the account, saves the
  /// pending profile, then sends the verification email (greeting the
  /// student by [displayName]). Returns null if the email was sent, or a
  /// message to show on the verify screen if Firebase refused; the account
  /// exists either way, and Resend can try again.
  Future<String?> registerStudentEmail(String email, {String displayName = ''}) async {
    final normalizedEmail = email.trim().toLowerCase();
    final name = displayName.trim();

    if (!normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      throw Exception(tr('Please use your UMS student email ending with @iluv.ums.edu.my.', 'Sila gunakan e-mel pelajar UMS anda yang berakhir dengan @iluv.ums.edu.my.'));
    }

    final UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: _generateTemporaryPassword(),
      );
    } on FirebaseAuthException catch (error) {
      _logAuthError('createUserWithEmailAndPassword (student)', error);
      if (error.code == 'email-already-in-use') {
        throw Exception(tr('This UMS email is already registered. Please sign in. If you never finished '
            'registering, use "Forgot Password?" on the sign-in screen to set a password, then sign in '
            'to continue where you left off.', 'E-mel UMS ini sudah didaftarkan. Sila log masuk. Jika anda belum selesai mendaftar, gunakan "Lupa Kata Laluan?" pada skrin log masuk untuk menetapkan kata laluan, kemudian log masuk untuk menyambung dari tempat anda berhenti.'));
      }
      throw Exception(_explainCreateAccountError(error));
    }
    final user = credential.user!;

    // Let Firebase handle the verification page itself. We intentionally do
    // NOT open the verification link inside the app -- email clients
    // commonly open links in a separate context, and this keeps things
    // simple: the student just returns to the app afterward, and it polls
    // for the change.
    final pendingProfile = UserProfile(
      userId: user.uid,
      displayName: name,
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

    // Profile first (before the email), so a failed send can never leave a
    // signed-in student without one.
    try {
      await _db.collection('users').doc(user.uid).set(pendingProfile.toMap(), SetOptions(merge: true));
    } catch (error) {
      throw Exception(_explainFirestoreWriteError(error));
    }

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

    try {
      await _sendVerificationEmail(user, displayName: name);
      _currentUser = _auth.currentUser ?? user;
      notifyListeners();
      return null;
    } catch (error) {
      return error.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> completeStudentRegistration(StudentDetailsData data) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception(tr('Your registration session has expired. Please start registration again.', 'Sesi pendaftaran anda telah tamat. Sila mulakan pendaftaran semula.'));
    }

    await user.reload();

    if (!user.emailVerified) {
      throw Exception(tr('Please verify your UMS student email before completing registration.', 'Sila sahkan e-mel pelajar UMS anda sebelum melengkapkan pendaftaran.'));
    }

    // reload() refreshes user.emailVerified locally, but the cached ID
    // token sent with Firestore requests can still carry the
    // pre-verification claim. Force a fresh token now so the writes below
    // aren't rejected with "Missing or insufficient permissions."
    await _refreshAuthToken(user);

    if (data.password.length < 6) {
      throw Exception(tr('Password must be at least 6 characters.', 'Kata laluan mestilah sekurang-kurangnya 6 aksara.'));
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

  String _explainCreateAccountError(FirebaseAuthException error) {
    switch (error.code) {
      case 'email-already-in-use':
        return tr('An account with this email already exists. Please sign in instead '
            '(or use Forgot Password if you don\'t remember it).', 'Akaun dengan e-mel ini sudah wujud. Sila log masuk (atau gunakan Lupa Kata Laluan jika anda tidak ingat kata laluannya).');
      case 'invalid-email':
        return tr('That does not look like a valid email address.', 'Alamat e-mel itu nampaknya tidak sah.');
      case 'weak-password':
        return tr('Please choose a stronger password (at least 6 characters).', 'Sila pilih kata laluan yang lebih kukuh (sekurang-kurangnya 6 aksara).');
      case 'operation-not-allowed':
        return tr('Email sign-up is turned off right now. Please continue with Google instead.', 'Pendaftaran dengan e-mel ditutup buat masa ini. Sila teruskan dengan Google.');
      case 'network-request-failed':
        return tr('No internet connection. Please check your connection and try again.', 'Tiada sambungan internet. Sila semak sambungan anda dan cuba lagi.');
      case 'too-many-requests':
        return tr('Too many attempts. Please wait a few minutes before trying again.', 'Terlalu banyak cubaan. Sila tunggu beberapa minit sebelum mencuba lagi.');
      default:
        return error.message ?? tr('Unable to create your account (${error.code}).', 'Akaun anda tidak dapat dibuat (${error.code}).');
    }
  }

  /// Creates a Campus Visitor account with email/password. The account is
  /// usable straight away (registrationStatus "complete"); the email stays
  /// "pending" until they open the link.
  ///
  /// Returns null if the verification email was sent, or a message to show
  /// on the verify screen if Firebase refused to send it. The account
  /// exists either way, so that is not treated as a failed registration.
  Future<String?> registerExternal(ExternalRegisterData data) async {
    final normalizedEmail = data.email.trim().toLowerCase();
    final displayName = data.displayName.trim();

    if (normalizedEmail.isEmpty) {
      throw Exception(tr('Please enter your email address.', 'Sila masukkan alamat e-mel anda.'));
    }

    // Keeps the external and student flows from ever colliding on the same
    // account.
    if (normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      throw Exception(tr('This is a UMS student email. Please register using the UMS Student option instead.', 'Ini ialah e-mel pelajar UMS. Sila daftar menggunakan pilihan Pelajar UMS.'));
    }

    final UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: data.password,
      );
    } on FirebaseAuthException catch (error) {
      _logAuthError('createUserWithEmailAndPassword', error);
      throw Exception(_explainCreateAccountError(error));
    }
    final user = credential.user!;

    final profile = UserProfile(
      userId: user.uid,
      displayName: displayName,
      email: normalizedEmail,
      userType: UserType.external,
      accountStatus: 'active',
      registrationStatus: 'complete',
      emailVerificationStatus: 'pending',
      createdAt: FieldValue.serverTimestamp(),
    );

    // Profile first: the auth-state listener is already polling for it, and
    // a visitor must never be left signed in without one.
    try {
      await _db.collection('users').doc(user.uid).set(profile.toMap(), SetOptions(merge: true));
    } catch (error) {
      throw Exception(_explainFirestoreWriteError(error));
    }

    String? emailWarning;
    try {
      await _sendVerificationEmail(user, displayName: displayName);
    } catch (error) {
      emailWarning = error.toString().replaceFirst('Exception: ', '');
    }

    _currentUser = _auth.currentUser ?? user;
    _userProfile = profile;
    _visitorVerifyPromptPending = true;
    _verifyBannerDismissed = false;
    _pendingNewEmail = null;
    notifyListeners();
    return emailWarning;
  }

  /// "Start exploring" on the visitor verify screen: go to the dashboard
  /// without verifying. Also lets visitors who registered before this
  /// change (still "pending_email_verification") into the app.
  Future<void> startExploringUnverified() async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null) {
      throw Exception(tr('Your session has ended. Please sign in again.', 'Sesi anda telah tamat. Sila log masuk semula.'));
    }
    if (profile == null) {
      throw Exception(tr('Your profile is still loading. Please try again in a moment.', 'Profil anda masih dimuatkan. Sila cuba lagi sebentar lagi.'));
    }

    if (profile.registrationStatus != 'complete') {
      // Not faked locally: routing re-reads this from Firestore next time.
      try {
        await _db.collection('users').doc(user.uid).set(
          {'registrationStatus': 'complete'},
          SetOptions(merge: true),
        );
      } catch (error) {
        throw Exception(_explainFirestoreWriteError(error));
      }
      _userProfile = profile.copyWith(registrationStatus: 'complete');
    }

    _visitorVerifyPromptPending = false;
    notifyListeners();
  }

  /// Records on a visitor's profile what Firebase Auth already knows: the
  /// email was verified, or changed through "Use a different email".
  /// Best-effort; returns the profile to use either way.
  Future<UserProfile> _syncVisitorEmailFields(User user, UserProfile profile) async {
    _flagReplacedPassword(user, profile);
    final authEmail = user.email?.trim().toLowerCase();
    final updates = <String, dynamic>{
      if (user.emailVerified && profile.emailVerificationStatus != 'verified') ...{
        'emailVerificationStatus': 'verified',
        'verifiedAt': FieldValue.serverTimestamp(),
      },
      if (authEmail != null && authEmail.isNotEmpty && authEmail != profile.email) 'email': authEmail,
    };
    if (updates.isEmpty) return profile;

    try {
      await _db.collection('users').doc(user.uid).set(updates, SetOptions(merge: true));
      if (authEmail == _pendingNewEmail) _pendingNewEmail = null;
      return profile.copyWith(
        email: updates['email'] as String?,
        emailVerificationStatus: user.emailVerified ? 'verified' : null,
      );
    } catch (error) {
      debugPrint('Could not sync the visitor email status yet. Continuing anyway: $error');
      return profile;
    }
  }

  /// Firebase's default "one account per email" rule: when someone signs in
  /// with Google (the trusted provider for Gmail addresses) on an email
  /// that was registered with a password but never verified, Firebase keeps
  /// the same account but REMOVES the password, so nobody who merely typed
  /// that address can keep access. Tell the user once why their password
  /// stopped working. Only visitors whose email was still "pending" can be
  /// in this state; the profile becomes "verified" right after.
  void _flagReplacedPassword(User user, UserProfile profile) {
    final providers = user.providerData.map((info) => info.providerId).toSet();
    if (profile.userType == UserType.external &&
        profile.emailVerificationStatus == 'pending' &&
        providers.contains('google.com') &&
        !providers.contains('password')) {
      _accountNotice = (
        tr('Signing in with Google now', 'Log masuk dengan Google sekarang'),
        tr(
          'This email was registered with a password that had not been verified yet, so for your '
              'security Google sign-in has replaced that password. Your account and progress are all '
              'still here.\n\nFrom now on, use Continue with Google. If you also want a password, use '
              '"Forgot Password?" on the sign-in screen to set a new one.',
          'E-mel ini didaftarkan dengan kata laluan yang belum disahkan, jadi demi keselamatan anda, '
              'log masuk Google telah menggantikan kata laluan itu. Akaun dan kemajuan anda masih ada.'
              '\n\nMulai sekarang, gunakan Teruskan dengan Google. Jika anda juga mahukan kata laluan, gunakan '
              '"Lupa Kata Laluan?" pada skrin log masuk untuk menetapkan kata laluan baharu.',
        ),
      );
    }
  }

  /// "Use a different email" on the visitor verify screen. Firebase sends
  /// a link to the new address and only switches the account to it once
  /// that link is opened, so a typo can never lock the visitor out. (The
  /// account can't simply be deleted and recreated: Firestore rules don't
  /// allow deleting a users document.)
  Future<void> changeVisitorEmail(String newEmail) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception(tr('Your session has ended. Please sign in again.', 'Sesi anda telah tamat. Sila log masuk semula.'));
    }

    final normalizedEmail = newEmail.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      throw Exception(tr('Please enter the email address you want to use.', 'Sila masukkan alamat e-mel yang ingin anda gunakan.'));
    }
    if (normalizedEmail == user.email?.toLowerCase()) {
      throw Exception(tr('That is already the email on this account. Tap Resend instead.', 'Itu sudah pun e-mel akaun ini. Ketik Hantar Semula.'));
    }
    if (normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      throw Exception(tr('This is a UMS student email. Students register with the UMS Student option instead.', 'Ini ialah e-mel pelajar UMS. Pelajar perlu mendaftar dengan pilihan Pelajar UMS.'));
    }

    try {
      await user.verifyBeforeUpdateEmail(normalizedEmail);
    } on FirebaseAuthException catch (error) {
      _logAuthError('verifyBeforeUpdateEmail', error);
      switch (error.code) {
        case 'email-already-in-use':
          throw Exception(tr('That email already has a UMSQuest account. Sign in with it instead.', 'E-mel itu sudah mempunyai akaun UMSQuest. Log masuk dengannya.'));
        case 'invalid-email':
        case 'invalid-new-email':
          throw Exception(tr('That does not look like a valid email address.', 'Alamat e-mel itu nampaknya tidak sah.'));
        case 'requires-recent-login':
          throw Exception(tr('For your security, please sign out and sign in again, then change your email.', 'Demi keselamatan anda, sila log keluar dan log masuk semula, kemudian tukar e-mel anda.'));
        case 'too-many-requests':
          _verificationEmailSentAt = DateTime.now();
          throw Exception(tr('Too many emails were requested. Please wait a few minutes and try again.', 'Terlalu banyak e-mel telah diminta. Sila tunggu beberapa minit dan cuba lagi.'));
        case 'network-request-failed':
          throw Exception(tr('No internet connection. Please check your connection and try again.', 'Tiada sambungan internet. Sila semak sambungan anda dan cuba lagi.'));
        default:
          throw Exception(error.message ?? tr('Could not send a link to that email (${error.code}).', 'Pautan tidak dapat dihantar ke e-mel itu (${error.code}).'));
      }
    }

    if (kDebugMode) {
      debugPrint('[AuthService] Firebase accepted the change-email link for $normalizedEmail (uid ${user.uid}).');
    }
    _pendingNewEmail = normalizedEmail;
    _verificationEmailSentAt = DateTime.now();
    notifyListeners();
  }

  Future<void> resendStudentVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception(tr('No active registration session found. Please start again.', 'Tiada sesi pendaftaran aktif ditemui. Sila mulakan semula.'));
    }
    final secondsLeft = _verificationCooldownSecondsLeft;
    if (secondsLeft > 0) {
      throw Exception(tr('Please wait $secondsLeft seconds before sending another email.', 'Sila tunggu $secondsLeft saat sebelum menghantar e-mel lain.'));
    }
    final name = _userProfile?.displayName;
    await _sendVerificationEmail(user, displayName: (name != null && name.trim().isNotEmpty) ? name : user.displayName);
    notifyListeners();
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
      throw Exception(tr('No active registration session found. Please start again.', 'Tiada sesi pendaftaran aktif ditemui. Sila mulakan semula.'));
    }
    final secondsLeft = _verificationCooldownSecondsLeft;
    if (secondsLeft > 0) {
      throw Exception(tr('Please wait $secondsLeft seconds before sending another email.', 'Sila tunggu $secondsLeft saat sebelum menghantar e-mel lain.'));
    }
    final name = _userProfile?.displayName;
    await _sendVerificationEmail(user, displayName: (name != null && name.trim().isNotEmpty) ? name : user.displayName);
    notifyListeners();
  }

  Future<bool> refreshExternalVerificationStatus() async {
    final user = _auth.currentUser;
    if (user == null) return false;

    try {
      await user.reload();
    } on FirebaseAuthException catch (error) {
      _logAuthError('reload', error);
      if (_isSessionGoneError(error)) {
        // Most often: the visitor opened a "Use a different email" link,
        // which ends every existing session for security.
        await _signOutWithNotice(_pendingNewEmail != null
            ? tr('Your email address was updated. Please sign in again with ${_pendingNewEmail!}.', 'Alamat e-mel anda telah dikemas kini. Sila log masuk semula dengan ${_pendingNewEmail!}.')
            : tr('Your sign-in session has ended. Please sign in again. '
                'If you just changed your email address, use the new one.', 'Sesi log masuk anda telah tamat. Sila log masuk semula. Jika anda baru menukar alamat e-mel, gunakan e-mel yang baharu.'));
        return false;
      }
      throw Exception(error.code == 'network-request-failed'
          ? tr('No internet connection. Please check your connection and try again.', 'Tiada sambungan internet. Sila semak sambungan anda dan cuba lagi.')
          : (error.message ?? tr('Could not check your verification status (${error.code}).', 'Status pengesahan anda tidak dapat disemak (${error.code}).')));
    }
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
    } else if (latestProfile?.userType == UserType.external) {
      // Already playing (registered after verification became optional):
      // just record that the email is now verified.
      _userProfile = await _syncVisitorEmailFields(refreshedUser, latestProfile!);
    } else if (latestProfile != null) {
      _userProfile = latestProfile;
    }

    _visitorVerifyPromptPending = false;
    notifyListeners();
    return true;
  }

  Future<void> resetPassword(String email) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (normalizedEmail.isEmpty) {
      throw Exception(tr('Please enter your email address.', 'Sila masukkan alamat e-mel anda.'));
    }

    try {
      await _auth.sendPasswordResetEmail(email: normalizedEmail);
    } on FirebaseAuthException catch (error) {
      switch (error.code) {
        case 'invalid-email':
          throw Exception(tr('That does not look like a valid email address.', 'Alamat e-mel itu nampaknya tidak sah.'));
        case 'user-not-found':
          throw Exception(tr('No UMSQuest account was found for that email address.', 'Tiada akaun UMSQuest ditemui untuk alamat e-mel itu.'));
        case 'too-many-requests':
          throw Exception(tr('Too many attempts. Please wait a few minutes before trying again.', 'Terlalu banyak cubaan. Sila tunggu beberapa minit sebelum mencuba lagi.'));
        default:
          throw Exception(error.message ?? tr('Unable to send the password reset email.', 'E-mel tetapan semula kata laluan tidak dapat dihantar.'));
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
      throw Exception(tr('Unable to sign in with Google: no ID token was returned.', 'Tidak dapat log masuk dengan Google: tiada token ID diterima.'));
    }

    final credential = GoogleAuthProvider.credential(idToken: idToken);

    try {
      return await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      _logAuthError('signInWithCredential (Google)', error);
      if (error.code == 'account-exists-with-different-credential') {
        throw _GoogleLinkNeeded(credential, error.email ?? account.email);
      }
      throw Exception(_explainGoogleSignInError(error));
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
        return tr('Sign-in was cancelled.', 'Log masuk telah dibatalkan.');
      }
      return error.description ?? tr('Unable to sign in with Google. Please try again.', 'Tidak dapat log masuk dengan Google. Sila cuba lagi.');
    }

    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'account-exists-with-different-credential':
          return tr('An account already exists with this email using a different sign-in method. '
              'Please sign in with your email and password instead.', 'Akaun dengan e-mel ini sudah wujud menggunakan kaedah log masuk lain. Sila log masuk dengan e-mel dan kata laluan anda.');
        case 'network-request-failed':
          return tr('Network error while contacting Google. Please check your connection and try again.', 'Ralat rangkaian semasa menghubungi Google. Sila semak sambungan anda dan cuba lagi.');
        default:
          return error.message ?? tr('Unable to sign in with Google. Please try again.', 'Tidak dapat log masuk dengan Google. Sila cuba lagi.');
      }
    }

    return error.toString();
  }

  /// Google Sign-In, shared by Android (google_sign_in) and the web
  /// (Firebase popup). Google is a Campus Visitor method only; UMS student
  /// emails are turned away.
  ///
  /// [fromRegistration] is true on the register screens:
  ///   - no profile yet: a Campus Visitor profile is created (registration)
  ///   - a profile exists: nothing is changed; returns alreadyRegistered so
  ///     the screen can ask "Continue to sign in?" (routing is held until
  ///     confirmExistingGoogleAccount / cancelExistingGoogleAccount)
  /// On the sign-in screen an existing profile signs straight in, and a
  /// missing one returns needsAccountSetup (AppRoot shows account setup)
  /// instead of creating anything.
  Future<GoogleAuthResult> signInWithGoogle({bool fromRegistration = false}) async {
    _holdRouting = true;
    var keepHold = false;
    try {
      UserCredential? userCredential;
      try {
        if (kIsWeb) {
          try {
            userCredential = await signInWithGooglePopup(_auth);
          } on FirebaseAuthException catch (error) {
            _logAuthError('signInWithPopup', error);
            if (error.code == 'account-exists-with-different-credential') {
              throw _GoogleLinkNeeded(error.credential, error.email);
            }
            throw Exception(_explainGoogleSignInError(error));
          } catch (error) {
            _logAuthError('signInWithPopup', error);
            throw Exception(_explainGoogleSignInError(error));
          }
        } else {
          userCredential = await _signInWithGoogleOnDevice();
        }
      } on _GoogleLinkNeeded catch (need) {
        final email = need.email?.trim().toLowerCase();
        if (email != null && email.endsWith('@iluv.ums.edu.my')) {
          throw Exception(tr('This is a UMS student email. Please sign in using your UMS student email and password.', 'Ini ialah e-mel pelajar UMS. Sila log masuk menggunakan e-mel pelajar UMS dan kata laluan anda.'));
        }
        _pendingLinkCredential = need.credential;
        _pendingLinkEmail = email;
        return GoogleAuthResult(GoogleAuthOutcome.needsPasswordToLink, email: email);
      }
      // The visitor cancelled the picker/popup themselves; nothing to report.
      if (userCredential == null) return const GoogleAuthResult(GoogleAuthOutcome.cancelled);

      final user = userCredential.user!;
      final normalizedEmail = (user.email ?? '').trim().toLowerCase();

      // Keeps this strictly separate from the UMS student flow, even if a
      // UMS email somehow signs in with Google.
      if (normalizedEmail.endsWith('@iluv.ums.edu.my')) {
        await _auth.signOut();
        throw Exception(tr('This is a UMS student email. Please register or sign in using the UMS Student option instead.', 'Ini ialah e-mel pelajar UMS. Sila daftar atau log masuk menggunakan pilihan Pelajar UMS.'));
      }

      UserProfile? profile;
      try {
        profile = await _getUserProfile(user.uid);
      } catch (error) {
        // Unknown is not the same as missing: never create or set up an
        // account on a failed read.
        debugPrint('Could not read the profile after Google sign-in: $error');
        await _auth.signOut();
        throw Exception(tr('Could not load your UMSQuest account. Please check your connection and try again.', 'Akaun UMSQuest anda tidak dapat dimuatkan. Sila semak sambungan anda dan cuba lagi.'));
      }

      if (await _enforceAccountStatus(user.uid, profile)) {
        return const GoogleAuthResult(GoogleAuthOutcome.cancelled);
      }

      if (profile != null) {
        _flagReplacedPassword(user, profile);
        if (fromRegistration) {
          _pendingGoogleProfile = profile;
          keepHold = true;
          return GoogleAuthResult(
            GoogleAuthOutcome.alreadyRegistered,
            existingType: profile.userType,
            email: normalizedEmail,
          );
        }
        _finishGoogleSignIn(user, profile);
        return GoogleAuthResult(GoogleAuthOutcome.signedIn, existingType: profile.userType);
      }

      if (!fromRegistration) {
        // Signed in, but there is no UMSQuest profile yet. Don't create
        // one silently: AppRoot asks them to finish setting up.
        _authNotice = null;
        _currentUser = user;
        _userProfile = null;
        _profileMissing = true;
        _startAccountStatusWatch(user.uid);
        return GoogleAuthResult(GoogleAuthOutcome.needsAccountSetup, email: normalizedEmail);
      }

      // Register flow, first time this Google account is used. Google has
      // already verified the email address itself, so the visitor account
      // is complete immediately -- no separate verification screen needed.
      final newProfile = await _createVisitorProfileFor(user);
      _finishGoogleSignIn(user, newProfile);
      return const GoogleAuthResult(GoogleAuthOutcome.signedIn, existingType: UserType.external);
    } finally {
      if (!keepHold) _holdRouting = false;
      notifyListeners();
    }
  }

  void _finishGoogleSignIn(User user, UserProfile profile) {
    unawaited(_recordSignIn(user.uid));
    _authNotice = null;
    _pendingGoogleProfile = null;
    _profileMissing = false;
    _currentUser = user;
    _userProfile = profile;
  }

  /// "Continue" in the "already has a UMSQuest account" dialog: sign in
  /// with the existing profile exactly as it is.
  Future<void> confirmExistingGoogleAccount() async {
    final user = _auth.currentUser;
    final profile = _pendingGoogleProfile;
    if (user != null && profile != null && profile.userId == user.uid) {
      _finishGoogleSignIn(user, profile);
    }
    _holdRouting = false;
    notifyListeners();
  }

  /// "Cancel" in the "already has a UMSQuest account" dialog.
  Future<void> cancelExistingGoogleAccount() async {
    _pendingGoogleProfile = null;
    if (!kIsWeb) {
      // Otherwise Android silently reuses the same Google account next time.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Not critical.
      }
    }
    await logout();
  }

  /// Writes a new Campus Visitor profile for the signed-in user. Used by
  /// Google registration and by "finish setting up your account".
  Future<UserProfile> _createVisitorProfileFor(User user) async {
    final verified = user.emailVerified;
    final newProfile = UserProfile(
      userId: user.uid,
      displayName: user.displayName ?? '',
      email: (user.email ?? '').trim().toLowerCase(),
      userType: UserType.external,
      accountStatus: 'active',
      registrationStatus: 'complete',
      emailVerificationStatus: verified ? 'verified' : 'pending',
      createdAt: FieldValue.serverTimestamp(),
      verifiedAt: verified ? FieldValue.serverTimestamp() : null,
    );

    try {
      await _db.collection('users').doc(user.uid).set(newProfile.toMap(), SetOptions(merge: true));
      return await _getUserProfile(user.uid) ?? newProfile;
    } catch (error) {
      debugPrint('Could not save the new visitor profile immediately. It will be retried on next sign-in: $error');
      return newProfile;
    }
  }

  /// "Let's finish setting up your account" -> Campus Visitor. Never
  /// overwrites a profile that turns out to exist after all.
  Future<void> completeAccountSetupAsVisitor() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception(tr('Your session has ended. Please sign in again.', 'Sesi anda telah tamat. Sila log masuk semula.'));
    }
    if ((user.email ?? '').toLowerCase().endsWith('@iluv.ums.edu.my')) {
      throw Exception(tr('This is a UMS student email. Please use the UMS Student option instead.', 'Ini ialah e-mel pelajar UMS. Sila gunakan pilihan Pelajar UMS.'));
    }

    final UserProfile? existing;
    try {
      existing = await _getUserProfile(user.uid);
    } catch (_) {
      throw Exception(tr('Could not reach UMSQuest. Please check your connection and try again.', 'UMSQuest tidak dapat dihubungi. Sila semak sambungan anda dan cuba lagi.'));
    }

    final profile = existing ?? await _createVisitorProfileFor(user);
    if (existing == null && !user.emailVerified && user.email != null) {
      // An email/password account that stopped half way: send the
      // verification email now (best-effort; the banner offers Resend).
      try {
        await _sendVerificationEmail(user, displayName: user.displayName);
      } catch (_) {}
    }

    unawaited(_recordSignIn(user.uid));
    _profileMissing = false;
    _currentUser = user;
    _userProfile = profile;
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Play as Guest (Firebase Anonymous Auth)
  // ---------------------------------------------------------------------

  /// Starts a guest session: an anonymous Firebase account plus a visitor
  /// profile marked isGuest: true, named like "Guest #4821".
  Future<void> playAsGuest() async {
    _holdRouting = true;
    _guestSetupInProgress = true;
    notifyListeners();
    try {
      final UserCredential credential;
      try {
        credential = await _auth.signInAnonymously();
      } on FirebaseAuthException catch (error) {
        _logAuthError('signInAnonymously', error);
        switch (error.code) {
          case 'operation-not-allowed':
          case 'admin-restricted-operation':
            throw Exception(tr('Guest play is not switched on yet. Please create an account instead.', 'Main sebagai tetamu belum dibuka. Sila buat akaun.'));
          case 'network-request-failed':
            throw Exception(tr('No internet connection. Please check your connection and try again.', 'Tiada sambungan internet. Sila semak sambungan anda dan cuba lagi.'));
          default:
            throw Exception(error.message ?? tr('Could not start a guest session (${error.code}).', 'Sesi tetamu tidak dapat dimulakan (${error.code}).'));
        }
      }
      final user = credential.user!;

      final profile = UserProfile(
        userId: user.uid,
        displayName: 'Guest #${1000 + Random.secure().nextInt(9000)}',
        email: '',
        userType: UserType.external,
        accountStatus: 'active',
        registrationStatus: 'complete',
        createdAt: FieldValue.serverTimestamp(),
        isGuest: true,
      );
      try {
        await _db.collection('users').doc(user.uid).set(profile.toMap(), SetOptions(merge: true));
      } catch (error) {
        try {
          await _auth.signOut();
        } catch (_) {}
        throw Exception(_explainFirestoreWriteError(error));
      }

      unawaited(_recordSignIn(user.uid));
      _authNotice = null;
      _profileMissing = false;
      _currentUser = user;
      _userProfile = profile;
    } finally {
      _guestSetupInProgress = false;
      _holdRouting = false;
      notifyListeners();
    }
  }

  /// After linking: marks the profile as a normal visitor on the SAME uid.
  /// Best-effort; if it fails, the next app open finishes it (see
  /// _handleAuthStateChanged).
  Future<UserProfile> _finishGuestConversion(
    User user,
    UserProfile profile, {
    required bool verified,
    String? displayName,
  }) async {
    // The ID token must show the new sign-in method before Firestore rules
    // stop treating this user as a guest.
    await _refreshAuthToken(user);

    final email = (user.email ?? '').trim().toLowerCase();
    final name = (displayName ?? '').trim();
    final updates = <String, dynamic>{
      'isGuest': false,
      'convertedFromGuestAt': FieldValue.serverTimestamp(),
      'email': email,
      if (name.isNotEmpty) 'displayName': name,
      'emailVerificationStatus': verified ? 'verified' : 'pending',
      if (verified) 'verifiedAt': FieldValue.serverTimestamp(),
    };
    try {
      await _db.collection('users').doc(user.uid).set(updates, SetOptions(merge: true));
    } catch (error) {
      debugPrint('Could not mark the guest account as saved yet. It will be retried on next app open: $error');
      return profile;
    }
    return profile.copyWith(
      isGuest: false,
      email: email,
      displayName: name.isNotEmpty ? name : null,
      emailVerificationStatus: verified ? 'verified' : 'pending',
    );
  }

  User _requireGuest() {
    final user = _auth.currentUser;
    if (user == null || !user.isAnonymous) {
      throw Exception(tr('You are not playing as a guest.', 'Anda tidak bermain sebagai tetamu.'));
    }
    return user;
  }

  /// "Save my progress" with Google: links Google to this guest account
  /// (same uid, nothing lost). Android uses google_sign_in, the web a popup.
  Future<GuestSaveResult> saveGuestWithGoogle() async {
    final user = _requireGuest();
    String? googleEmail;
    try {
      if (kIsWeb) {
        await linkGoogleWithPopup(user);
      } else {
        late final GoogleSignInAccount account;
        try {
          account = await GoogleSignIn.instance.authenticate();
        } on GoogleSignInException catch (error) {
          if (error.code == GoogleSignInExceptionCode.canceled) {
            return const GuestSaveResult(GuestSaveOutcome.cancelled);
          }
          throw Exception(_explainGoogleSignInError(error));
        }
        googleEmail = account.email.toLowerCase();
        if (googleEmail.endsWith('@iluv.ums.edu.my')) {
          await _signOutOfGooglePicker();
          throw Exception(tr('This is a UMS student email. A guest can be saved as a Campus Visitor only.', 'Ini ialah e-mel pelajar UMS. Tetamu hanya boleh disimpan sebagai Pelawat Kampus.'));
        }
        final idToken = account.authentication.idToken;
        if (idToken == null) {
          throw Exception(tr('Unable to sign in with Google: no ID token was returned.', 'Tidak dapat log masuk dengan Google: tiada token ID diterima.'));
        }
        await user.linkWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      }
    } on FirebaseAuthException catch (error) {
      _logAuthError('link Google to guest', error);
      switch (error.code) {
        case 'credential-already-in-use':
        case 'email-already-in-use':
        case 'account-exists-with-different-credential':
          final email = error.email ?? googleEmail;
          await _signOutOfGooglePicker();
          return GuestSaveResult(GuestSaveOutcome.alreadyExists, email: email, viaGoogle: true);
        case 'provider-already-linked':
          break;
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
          return const GuestSaveResult(GuestSaveOutcome.cancelled);
        case 'popup-blocked':
          throw Exception(tr('Your browser blocked the Google sign-in window. Allow pop-ups for this site, then try again.', 'Pelayar anda menyekat tetingkap log masuk Google. Benarkan tetingkap timbul untuk laman ini, kemudian cuba lagi.'));
        default:
          throw Exception(_explainGoogleSignInError(error));
      }
    }

    final linked = _auth.currentUser ?? user;
    // The web popup can't be checked beforehand: undo a UMS student link.
    if ((linked.email ?? '').toLowerCase().endsWith('@iluv.ums.edu.my')) {
      try {
        await linked.unlink('google.com');
      } catch (_) {}
      throw Exception(tr('This is a UMS student email. A guest can be saved as a Campus Visitor only.', 'Ini ialah e-mel pelajar UMS. Tetamu hanya boleh disimpan sebagai Pelawat Kampus.'));
    }

    final profile = _userProfile;
    if (profile != null) {
      final googleName = linked.displayName?.trim() ?? '';
      _userProfile = await _finishGuestConversion(
        linked,
        profile,
        verified: true,
        // Keep a name the player chose; replace only the generated one.
        displayName: profile.displayName.startsWith('Guest #') && googleName.isNotEmpty ? googleName : null,
      );
    }
    _currentUser = linked;
    _accountNotice = (
      tr('Progress saved', 'Kemajuan disimpan'),
      tr(
        'Your guest progress is now saved to your Google account. Sign in with Google on any device to keep playing.',
        'Kemajuan tetamu anda kini disimpan dalam akaun Google anda. Log masuk dengan Google pada mana-mana peranti untuk terus bermain.',
      ),
    );
    notifyListeners();
    return const GuestSaveResult(GuestSaveOutcome.saved);
  }

  /// "Save my progress" with email and password: links them to this guest
  /// account (same uid) and sends the verification email (like any visitor,
  /// they can keep playing before verifying).
  Future<GuestSaveResult> saveGuestWithEmail({
    required String displayName,
    required String email,
    required String password,
  }) async {
    final user = _requireGuest();
    final name = displayName.trim();
    final normalizedEmail = email.trim().toLowerCase();

    if (name.isEmpty) throw Exception(tr('Please enter your full name.', 'Sila masukkan nama penuh anda.'));
    if (normalizedEmail.isEmpty) throw Exception(tr('Please enter your email address.', 'Sila masukkan alamat e-mel anda.'));
    if (normalizedEmail.endsWith('@iluv.ums.edu.my')) {
      throw Exception(tr('This is a UMS student email. A guest can be saved as a Campus Visitor only.', 'Ini ialah e-mel pelajar UMS. Tetamu hanya boleh disimpan sebagai Pelawat Kampus.'));
    }
    if (password.length < 6) throw Exception(tr('Password must be at least 6 characters.', 'Kata laluan mestilah sekurang-kurangnya 6 aksara.'));

    try {
      await user.linkWithCredential(EmailAuthProvider.credential(email: normalizedEmail, password: password));
    } on FirebaseAuthException catch (error) {
      _logAuthError('link email/password to guest', error);
      switch (error.code) {
        case 'email-already-in-use':
        case 'credential-already-in-use':
          _guestConflictEmail = normalizedEmail;
          _guestConflictPassword = password;
          return GuestSaveResult(GuestSaveOutcome.alreadyExists, email: normalizedEmail);
        default:
          throw Exception(_explainCreateAccountError(error));
      }
    }

    final linked = _auth.currentUser ?? user;
    final profile = _userProfile;
    if (profile != null) {
      _userProfile = await _finishGuestConversion(linked, profile, verified: false, displayName: name);
    }
    _currentUser = linked;

    String? emailWarning;
    try {
      await _sendVerificationEmail(linked, displayName: name);
      _currentUser = _auth.currentUser ?? linked;
    } catch (error) {
      emailWarning = error.toString().replaceFirst('Exception: ', '');
    }
    _verifyBannerDismissed = false;
    _accountNotice = (
      tr('Progress saved', 'Kemajuan disimpan'),
      emailWarning == null
          ? tr(
              'Your guest progress is now saved to $normalizedEmail. We sent you a verification email; '
                  'you can keep playing while you verify.',
              'Kemajuan tetamu anda kini disimpan ke $normalizedEmail. Kami telah menghantar e-mel pengesahan kepada anda; '
                  'anda boleh terus bermain sementara menunggu pengesahan.',
            )
          : tr('Your guest progress is now saved to $normalizedEmail. $emailWarning',
              'Kemajuan tetamu anda kini disimpan ke $normalizedEmail. $emailWarning'),
    );
    notifyListeners();
    return const GuestSaveResult(GuestSaveOutcome.saved);
  }

  /// "Sign in to that account" after alreadyExists. The guest progress
  /// stays behind (Firebase can't merge two accounts). Email: uses the
  /// password just typed. Google: runs the normal Google sign-in, so every
  /// Stage B case (setup, password link) is handled the same way.
  Future<GoogleAuthResult?> switchFromGuestToExistingAccount({required bool google}) async {
    final email = _guestConflictEmail;
    final password = _guestConflictPassword;
    _guestConflictEmail = null;
    _guestConflictPassword = null;

    await logout();
    if (google) {
      return signInWithGoogle();
    }
    if (email == null || password == null) return null;
    try {
      await login(email, password);
    } catch (error) {
      _authNotice = tr(
        '${error.toString().replaceFirst('Exception: ', '')} You can sign in to $email below.',
        '${error.toString().replaceFirst('Exception: ', '')} Anda boleh log masuk ke $email di bawah.',
      );
      notifyListeners();
    }
    return null;
  }

  /// "Keep playing as guest" after alreadyExists.
  void clearGuestConflict() {
    _guestConflictEmail = null;
    _guestConflictPassword = null;
  }

  Future<void> _signOutOfGooglePicker() async {
    if (kIsWeb) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }

  /// The email the pending Google link is for (if Firebase reported it).
  String? get pendingLinkEmail => _pendingLinkEmail;

  /// Signs in with the existing account's password, then connects the
  /// Google account to that SAME account, so both sign-in methods work and
  /// there is still only one UMSQuest account. Throws (and stays signed
  /// out) if the password is wrong. If signing in works but Google can't be
  /// connected, the user stays signed in and the dashboard explains why.
  Future<void> linkPendingGoogleWithPassword({required String email, required String password}) async {
    final normalizedEmail = (_pendingLinkEmail ?? email).trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      throw Exception(tr('Please enter your email and password.', 'Sila masukkan e-mel dan kata laluan anda.'));
    }

    final UserCredential credential;
    _holdRouting = true;
    try {
      credential = await _auth.signInWithEmailAndPassword(email: normalizedEmail, password: password);
    } on FirebaseAuthException catch (error) {
      _holdRouting = false;
      _logAuthError('signInWithEmailAndPassword (before linking Google)', error);
      throw Exception(_explainPasswordSignInError(error));
    }

    final user = credential.user!;
    (String, String)? notice;
    try {
      final pending = _pendingLinkCredential;
      if (pending != null) {
        await user.linkWithCredential(pending);
      } else if (kIsWeb) {
        // Firebase didn't hand back the Google credential: ask Google again.
        await linkGoogleWithPopup(user);
      } else {
        throw FirebaseAuthException(code: 'missing-credential');
      }
      await user.reload();
      notice = (
        tr('Google connected', 'Google disambungkan'),
        tr(
          'You can now sign in to this UMSQuest account with Google or with your email and password.',
          'Kini anda boleh log masuk ke akaun UMSQuest ini dengan Google atau dengan e-mel dan kata laluan anda.',
        ),
      );
    } on FirebaseAuthException catch (error) {
      _logAuthError('linkWithCredential (Google)', error);
      switch (error.code) {
        case 'provider-already-linked':
          break;
        case 'credential-already-in-use':
          notice = (
            tr('Google not connected', 'Google tidak disambungkan'),
            tr('That Google account is already used by a different UMSQuest account, so it could not be '
                'added to this one. You are signed in with your email and password.', 'Akaun Google itu sudah digunakan oleh akaun UMSQuest lain, jadi ia tidak dapat ditambah pada akaun ini. Anda telah log masuk dengan e-mel dan kata laluan anda.'),
          );
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
        case 'popup-blocked':
          notice = (
            tr('Google not connected', 'Google tidak disambungkan'),
            tr('The Google window was closed or blocked, so Google was not connected. You are signed in '
                'with your email and password. Sign out and choose Continue with Google to try again.', 'Tetingkap Google telah ditutup atau disekat, jadi Google tidak disambungkan. Anda telah log masuk dengan e-mel dan kata laluan anda. Log keluar dan pilih Teruskan dengan Google untuk mencuba lagi.'),
          );
        default:
          notice = (
            tr('Google not connected', 'Google tidak disambungkan'),
            tr('You are signed in with your email and password, but Google could not be connected '
                '(${error.code}). Sign out and choose Continue with Google to try again.', 'Anda telah log masuk dengan e-mel dan kata laluan anda, tetapi Google tidak dapat disambungkan (${error.code}). Log keluar dan pilih Teruskan dengan Google untuk mencuba lagi.'),
          );
      }
    }

    _pendingLinkCredential = null;
    _pendingLinkEmail = null;
    try {
      await _completePasswordSignIn(_auth.currentUser ?? user);
      // Not if the account turned out to be suspended (already signed out).
      if (_currentUser != null) _accountNotice ??= notice;
    } finally {
      _holdRouting = false;
      notifyListeners();
    }
  }

  /// "Cancel" in the connect-Google dialog: nothing was signed in.
  Future<void> cancelPendingGoogleLink() async {
    _pendingLinkCredential = null;
    _pendingLinkEmail = null;
    if (!kIsWeb) {
      // So the next attempt shows the Google account picker again.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    notifyListeners();
  }

  String _explainPasswordSignInError(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-credential':
      case 'invalid-login-credentials':
      case 'wrong-password':
      case 'user-not-found':
        return tr('Wrong email or password. If you signed up with Google, use Continue with Google instead.', 'E-mel atau kata laluan salah. Jika anda mendaftar dengan Google, gunakan Teruskan dengan Google.');
      case 'invalid-email':
        return tr('That does not look like a valid email address.', 'Alamat e-mel itu nampaknya tidak sah.');
      case 'user-disabled':
        return tr('This account has been disabled. Please contact the UMSQuest team.', 'Akaun ini telah dinyahdayakan. Sila hubungi pasukan UMSQuest.');
      case 'too-many-requests':
        return tr('Too many attempts. Please wait a few minutes, or use Forgot Password.', 'Terlalu banyak cubaan. Sila tunggu beberapa minit, atau gunakan Lupa Kata Laluan.');
      case 'network-request-failed':
        return tr('No internet connection. Please check your connection and try again.', 'Tiada sambungan internet. Sila semak sambungan anda dan cuba lagi.');
      case 'channel-error':
        return tr('Please enter your email and password.', 'Sila masukkan e-mel dan kata laluan anda.');
      default:
        return error.message ?? tr('Unable to sign in (${error.code}).', 'Tidak dapat log masuk (${error.code}).');
    }
  }

  Future<void> login(String email, String password) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      throw Exception(tr('Please enter your email and password.', 'Sila masukkan e-mel dan kata laluan anda.'));
    }

    final UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      _logAuthError('signInWithEmailAndPassword', error);
      throw Exception(_explainPasswordSignInError(error));
    }
    await _completePasswordSignIn(credential.user!);
  }

  /// Everything after a successful email/password sign-in: account status,
  /// resuming a registration, and local state. Shared by login() and
  /// linkPendingGoogleWithPassword().
  Future<void> _completePasswordSignIn(User user) async {
    _authNotice = null;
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
    _profileMissing = profile == null;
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
      throw Exception(tr('You need to be signed in to update your profile.', 'Anda perlu log masuk untuk mengemas kini profil anda.'));
    }

    if (displayName != null && displayName.trim().isEmpty) {
      throw Exception(tr('Display name cannot be empty.', 'Nama paparan tidak boleh kosong.'));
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

    // Best effort, like the frame and banner mirrors below: the leaderboard
    // entry (readable by every signed-in player) follows the new
    // visibility now. Guests have no entry.
    if (profileVisibility != null && profileVisibility != profile.profileVisibility && !isGuest) {
      try {
        await LeaderboardService().applyVisibility(user.uid, visibility: profileVisibility, bio: _userProfile?.bio);
      } catch (_) {
        // No entry yet, or offline: the next stats sync writes it.
      }
    }
  }

  /// Wears a claimed Profile Frame reward (or takes it off with null).
  /// Saved on the profile and mirrored to the leaderboard entry, so other
  /// players see it too.
  Future<void> setEquippedFrame(String? rewardId) async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null || profile == null) {
      throw Exception(tr('You need to be signed in to do this.', 'Anda perlu log masuk untuk melakukan ini.'));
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
      LeaderboardService.forgetEntries();
    } catch (_) {
      // Not critical: the next dashboard sync writes it.
    }

    _userProfile = rewardId == null ? profile.copyWith(clearEquippedFrame: true) : profile.copyWith(equippedFrameId: rewardId);
    notifyListeners();
  }

  /// Sets the player's profile banner ([bytes], a compressed picture) or
  /// removes it (null). The picture goes to `profileBanners` (see
  /// ProfileBannerService); its version is saved on the profile and
  /// mirrored to the leaderboard entry, so the popup knows to show it.
  /// Guests can't have one (the rules keep them out, like the leaderboard).
  /// One-time clean-up for photos saved before stripPhotoMetadata existed
  /// (December 2026): they may still carry the camera's GPS position, and
  /// the profile photo and banner are readable by every signed-in player.
  /// Re-saves each one without its metadata, only if it has any. Runs once
  /// per player on this device (a shared_preferences flag); a failure
  /// (offline, maintenance) leaves the flag unset, so it tries again next
  /// time. Called by the dashboard before it syncs the leaderboard entry,
  /// so the entry picks up the clean photo in the same visit.
  Future<void> cleanPhotoMetadataOnce() async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null || profile == null) return;
    final key = 'photoMetadataCleaned_v1_${user.uid}';
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(key) ?? false) return;

      final photo = profile.photoBase64;
      if (photo != null && photo.isNotEmpty) {
        final clean = _withoutMetadata(base64Decode(photo));
        if (clean != null) await updateProfile(photoBase64: base64Encode(clean));
      }

      if (profile.bannerVersion != null && !isGuest) {
        final banner = await ProfileBannerService.instance.readStored(user.uid);
        final clean = banner == null ? null : _withoutMetadata(banner);
        if (clean != null) await setProfileBanner(clean);
      }

      await prefs.setBool(key, true);
    } catch (error) {
      debugPrint('Photo metadata clean-up will retry next time: $error');
    }
  }

  /// [bytes] without metadata, or null when there was none to remove (or
  /// the picture can't be read, so there's nothing this can fix).
  static Uint8List? _withoutMetadata(Uint8List bytes) {
    try {
      final clean = stripPhotoMetadata(bytes);
      return listEquals(clean, bytes) ? null : clean;
    } on StateError {
      return null;
    }
  }

  Future<void> setProfileBanner(Uint8List? bytes) async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null || profile == null) {
      throw Exception(tr('You need to be signed in to do this.', 'Anda perlu log masuk untuk melakukan ini.'));
    }
    if (isGuest) {
      throw Exception(tr('Save your progress first to add a banner.', 'Simpan kemajuan anda dahulu untuk menambah sepanduk.'));
    }
    // base64 makes 3 bytes into 4 characters.
    if (bytes != null && (bytes.length + 2) ~/ 3 * 4 > ProfileBannerService.maxBase64Length) {
      throw Exception(tr('That picture is too big for a banner. Please choose a smaller one.', 'Gambar itu terlalu besar untuk sepanduk. Sila pilih gambar yang lebih kecil.'));
    }

    final banners = ProfileBannerService.instance;
    int? version;
    try {
      if (bytes == null) {
        await banners.remove(user.uid);
      } else {
        version = await banners.save(user.uid, bytes);
      }
      await _db.collection('users').doc(user.uid).set(
        {'bannerVersion': version ?? FieldValue.delete()},
        SetOptions(merge: true),
      );
    } catch (error) {
      throw Exception(_explainFirestoreWriteError(error));
    }

    // Only updates an existing entry -- the dashboard creates it.
    try {
      await _db.collection('leaderboardEntries').doc(user.uid).update({'bannerVersion': version ?? FieldValue.delete()});
      LeaderboardService.forgetEntries();
    } catch (_) {
      // Not critical: the next dashboard sync writes it.
    }

    _userProfile = version == null ? profile.copyWith(clearBanner: true) : profile.copyWith(bannerVersion: version);
    notifyListeners();
  }

  /// Saves which App Theme reward the player uses (null = standard
  /// colours), so it follows them to other devices. ThemeService applies it.
  Future<void> setActiveTheme(String? rewardId) async {
    final user = _auth.currentUser;
    final profile = _userProfile;
    if (user == null || profile == null) {
      throw Exception(tr('You need to be signed in to do this.', 'Anda perlu log masuk untuk melakukan ini.'));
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
      throw Exception(tr('You need to be signed in to do this.', 'Anda perlu log masuk untuk melakukan ini.'));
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
          throw Exception(tr('Your current password is incorrect.', 'Kata laluan semasa anda tidak betul.'));
        case 'too-many-requests':
          throw Exception(tr('Too many attempts. Please wait a few minutes before trying again.', 'Terlalu banyak cubaan. Sila tunggu beberapa minit sebelum mencuba lagi.'));
        default:
          throw Exception(error.message ?? tr('Could not verify your current password.', 'Kata laluan semasa anda tidak dapat disahkan.'));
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
      throw Exception(tr('You need to be signed in to change your password.', 'Anda perlu log masuk untuk menukar kata laluan anda.'));
    }
    if (newPassword.length < 6) {
      throw Exception(tr('New password must be at least 6 characters.', 'Kata laluan baharu mestilah sekurang-kurangnya 6 aksara.'));
    }

    try {
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (error) {
      throw Exception(error.message ?? tr('Could not update your password.', 'Kata laluan anda tidak dapat dikemas kini.'));
    }
  }

  Future<void> logout() async {
    await _stopAccountStatusWatch();
    await _auth.signOut();
    _resetVerificationState();
    _currentUser = null;
    _userProfile = null;
    notifyListeners();
  }
}

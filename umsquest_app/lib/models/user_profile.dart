/// Direct Dart port of the web app's types.ts.
enum UserType {
  student,
  external;

  String get value => this == UserType.student ? 'student' : 'external';

  static UserType fromValue(String? value) {
    return value == 'student' ? UserType.student : UserType.external;
  }
}

class UserProfile {
  final String userId;
  final String displayName;
  final String email;
  final UserType userType;
  final String accountStatus; // 'active' | 'inactive' | 'suspended'
  final String? registrationStatus; // 'pending_email_verification' | 'pending_details' | 'complete'
  final String? studentId;
  final String? faculty;
  final String? emailVerificationStatus; // 'pending' | 'verified'
  final dynamic createdAt;
  final dynamic verifiedAt;

  /// Short personal blurb, editable via EditProfileScreen. Shown on the
  /// user's own profile only -- not propagated to the leaderboard (a
  /// leaderboard row has no room for a blurb; name + photo are what
  /// actually appear there).
  final String? bio;

  /// A small, heavily compressed profile photo, base64-encoded and stored
  /// directly on this document -- deliberately NOT Firebase Storage, same
  /// reasoning as the photo-mode quest decision: avoids needing the paid
  /// Blaze plan. image_picker's own maxWidth/maxHeight/imageQuality keep
  /// this small enough (tens of KB) to comfortably fit as a Firestore
  /// field. Shown on both this user's own profile AND their leaderboard
  /// entry (see LeaderboardEntry) -- falls back to a colored initial
  /// letter wherever it's null (see UserAvatar).
  final String? photoBase64;

  /// 'public' or 'private' -- controls whether OTHER users can see this
  /// profile's photo/level/badges/bio when they tap it from the
  /// leaderboard (see PlayerProfileDialog). Enforced client-side, not via
  /// Firestore rules -- this is a cosmetic social setting, not sensitive
  /// data, so the simpler approach is the right amount of engineering for
  /// it right now.
  final String profileVisibility;

  /// The Profile Frame reward currently worn around the photo (a reward
  /// ID), or null. Mirrored to the leaderboard entry as frameId.
  final String? equippedFrameId;

  /// When the player last changed their profile banner (milliseconds), or
  /// null without one. The picture is in `profileBanners/{userId}`
  /// (ProfileBannerService), not here, so signing in stays light. Mirrored
  /// to the leaderboard entry.
  final int? bannerVersion;

  /// The App Theme reward in use (a reward ID), or null for the standard
  /// colours. Applied by ThemeService.
  final String? activeThemeId;

  /// A "Play as Guest" (Firebase Anonymous Auth) player who hasn't saved
  /// their account yet. Stored as isGuest: true; set to false (with
  /// convertedFromGuestAt) once they link Google or email/password.
  /// userType stays 'external', so guests get every visitor feature.
  final bool isGuest;

  const UserProfile({
    required this.userId,
    required this.displayName,
    required this.email,
    required this.userType,
    required this.accountStatus,
    this.registrationStatus,
    this.studentId,
    this.faculty,
    this.emailVerificationStatus,
    this.createdAt,
    this.verifiedAt,
    this.bio,
    this.photoBase64,
    this.profileVisibility = 'public',
    this.equippedFrameId,
    this.bannerVersion,
    this.activeThemeId,
    this.isGuest = false,
  });

  bool get isComplete => registrationStatus == 'complete';

  UserProfile copyWith({
    String? displayName,
    String? email,
    String? accountStatus,
    String? registrationStatus,
    String? studentId,
    String? faculty,
    String? emailVerificationStatus,
    dynamic verifiedAt,
    String? bio,
    String? photoBase64,
    String? profileVisibility,
    String? equippedFrameId,
    bool clearEquippedFrame = false,
    int? bannerVersion,
    bool clearBanner = false,
    String? activeThemeId,
    bool clearActiveTheme = false,
    bool? isGuest,
  }) {
    return UserProfile(
      userId: userId,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      userType: userType,
      accountStatus: accountStatus ?? this.accountStatus,
      registrationStatus: registrationStatus ?? this.registrationStatus,
      studentId: studentId ?? this.studentId,
      faculty: faculty ?? this.faculty,
      emailVerificationStatus: emailVerificationStatus ?? this.emailVerificationStatus,
      createdAt: createdAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      bio: bio ?? this.bio,
      photoBase64: photoBase64 ?? this.photoBase64,
      profileVisibility: profileVisibility ?? this.profileVisibility,
      equippedFrameId: clearEquippedFrame ? null : (equippedFrameId ?? this.equippedFrameId),
      bannerVersion: clearBanner ? null : (bannerVersion ?? this.bannerVersion),
      activeThemeId: clearActiveTheme ? null : (activeThemeId ?? this.activeThemeId),
      isGuest: isGuest ?? this.isGuest,
    );
  }

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      userId: map['userId'] as String? ?? '',
      displayName: map['displayName'] as String? ?? '',
      email: map['email'] as String? ?? '',
      userType: UserType.fromValue(map['userType'] as String?),
      accountStatus: map['accountStatus'] as String? ?? 'active',
      registrationStatus: map['registrationStatus'] as String?,
      studentId: map['studentId'] as String?,
      faculty: map['faculty'] as String?,
      emailVerificationStatus: map['emailVerificationStatus'] as String?,
      createdAt: map['createdAt'],
      verifiedAt: map['verifiedAt'],
      bio: map['bio'] as String?,
      photoBase64: map['photoBase64'] as String?,
      profileVisibility: map['profileVisibility'] as String? ?? 'public',
      equippedFrameId: map['equippedFrameId'] as String?,
      bannerVersion: (map['bannerVersion'] as num?)?.toInt(),
      activeThemeId: map['activeThemeId'] as String?,
      isGuest: map['isGuest'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'displayName': displayName,
      'email': email,
      'userType': userType.value,
      'accountStatus': accountStatus,
      if (registrationStatus != null) 'registrationStatus': registrationStatus,
      if (studentId != null) 'studentId': studentId,
      if (faculty != null) 'faculty': faculty,
      if (emailVerificationStatus != null) 'emailVerificationStatus': emailVerificationStatus,
      if (createdAt != null) 'createdAt': createdAt,
      if (verifiedAt != null) 'verifiedAt': verifiedAt,
      if (bio != null) 'bio': bio,
      if (photoBase64 != null) 'photoBase64': photoBase64,
      'profileVisibility': profileVisibility,
      if (equippedFrameId != null) 'equippedFrameId': equippedFrameId,
      if (bannerVersion != null) 'bannerVersion': bannerVersion,
      if (activeThemeId != null) 'activeThemeId': activeThemeId,
      if (isGuest) 'isGuest': true,
    };
  }
}

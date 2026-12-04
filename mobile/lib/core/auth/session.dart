enum Role {
  seeker,
  recruiter,
  admin;

  static Role parse(String value) => switch (value) {
    'SEEKER' => Role.seeker,
    'RECRUITER' => Role.recruiter,
    'ADMIN' => Role.admin,
    _ => throw FormatException('Unknown role: $value'),
  };

  /// Where each role lands after signing in.
  String get homePath => '/$name';
}

class AppUser {
  const AppUser({
    required this.id,
    required this.role,
    this.phone,
    this.email,
    this.mustChangePassword = false,
    this.displayName,
    this.companyName,
    this.profileComplete = true,
  });

  final String id;
  final Role role;
  final String? phone;
  final String? email;

  /// Staff signed in with an admin-issued temporary password; nothing else works until changed.
  final bool mustChangePassword;

  /// The recruiter's name, or the seeker's name once their profile is saved.
  final String? displayName;

  /// Recruiters only.
  final String? companyName;

  /// Seekers: false until onboarding is saved; the app shows nothing else until then.
  /// Always true for staff.
  final bool profileComplete;

  bool get isStaff => role != Role.seeker;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String,
    role: Role.parse(json['role'] as String),
    phone: json['phone'] as String?,
    email: json['email'] as String?,
    mustChangePassword: json['mustChangePassword'] as bool? ?? false,
    displayName: json['displayName'] as String?,
    companyName: json['companyName'] as String?,
    profileComplete: json['profileComplete'] as bool? ?? true,
  );

  /// After the seeker saves their profile.
  AppUser withProfile(String fullName) => AppUser(
    id: id,
    role: role,
    phone: phone,
    email: email,
    mustChangePassword: mustChangePassword,
    displayName: fullName,
    companyName: companyName,
    profileComplete: true,
  );

  /// What to show as "signed in as".
  String get displayIdentifier => phone ?? email ?? '';
}

/// A signed-in session. Only [refreshToken] is persisted; the access token lives in memory.
class Session {
  const Session({required this.accessToken, required this.refreshToken, required this.user});

  final String accessToken;
  final String refreshToken;
  final AppUser user;

  factory Session.fromJson(Map<String, dynamic> json) => Session(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
  );
}

/// The server's answer to "send me a code".
class OtpChallenge {
  const OtpChallenge({
    required this.challengeId,
    required this.channel,
    required this.expiresInSeconds,
    required this.destination,
    this.demoCode,
  });

  final String challengeId;
  final String channel; // SMS or EMAIL
  final int expiresInSeconds;

  /// What the candidate typed, shown back on the code screen.
  final String destination;

  /// Only sent by a server in demo mode (D-68), so testers can sign in without SMS or email.
  final String? demoCode;

  bool get isEmail => channel == 'EMAIL';
}

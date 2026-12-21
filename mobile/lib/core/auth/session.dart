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

/// Where a recruiter's company request stands (D-72).
class Membership {
  const Membership({
    required this.status,
    this.companyId,
    this.companyName,
    this.companyApproval,
    this.companyActive = false,
    this.companyAdmin = false,
    this.jobTitle,
  });

  /// NONE (no company yet), PENDING (asked to join), ACTIVE, REJECTED or REMOVED.
  final String status;
  final String? companyId;
  final String? companyName;

  /// PENDING until the JobDrives team approves a newly registered company.
  final String? companyApproval;
  final bool companyActive;
  final bool companyAdmin;
  final String? jobTitle;

  static const none = Membership(status: 'NONE');

  /// May create and run drives.
  bool get canRecruit => status == 'ACTIVE' && companyApproval == 'APPROVED' && companyActive;

  factory Membership.fromJson(Map<String, dynamic> j) => Membership(
    status: j['status'] as String? ?? 'NONE',
    companyId: j['companyId'] as String?,
    companyName: j['companyName'] as String?,
    companyApproval: j['companyApproval'] as String?,
    companyActive: j['companyActive'] as bool? ?? false,
    companyAdmin: j['companyAdmin'] as bool? ?? false,
    jobTitle: j['jobTitle'] as String?,
  );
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
    this.membership,
    this.hasPassword = true,
    this.googleLinked = false,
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

  /// Recruiters and admins: their company and whether they may recruit yet.
  final Membership? membership;
  final bool hasPassword;
  final bool googleLinked;

  bool get isStaff => role != Role.seeker;

  /// Recruiters (and the platform admin, for their own company) once their company approves them.
  bool get canRecruit => membership?.canRecruit ?? false;

  bool get isCompanyAdmin => canRecruit && (membership?.companyAdmin ?? false);

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String,
    role: Role.parse(json['role'] as String),
    phone: json['phone'] as String?,
    email: json['email'] as String?,
    mustChangePassword: json['mustChangePassword'] as bool? ?? false,
    displayName: json['displayName'] as String?,
    companyName: json['companyName'] as String?,
    profileComplete: json['profileComplete'] as bool? ?? true,
    membership: json['membership'] is Map ? Membership.fromJson(json['membership'] as Map<String, dynamic>) : null,
    hasPassword: json['hasPassword'] as bool? ?? true,
    googleLinked: json['googleLinked'] as bool? ?? false,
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
    membership: membership,
    hasPassword: hasPassword,
    googleLinked: googleLinked,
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

/// A 6-digit code we emailed: to confirm a new account's address, or to reset a password.
class EmailCode {
  const EmailCode({required this.challengeId, required this.email});

  final String challengeId;
  final String email;
}

/// What the sign-in screen may offer, from GET /api/v1/public/config.
class SiteConfig {
  const SiteConfig({this.googleClientId, this.emailCodes = false, this.googleDrive = false});

  final String? googleClientId;
  final bool emailCodes;
  final bool googleDrive;

  factory SiteConfig.fromJson(Map<String, dynamic> j) => SiteConfig(
    googleClientId: j['googleClientId'] as String?,
    emailCodes: j['emailCodes'] as bool? ?? false,
    googleDrive: j['googleDrive'] as bool? ?? false,
  );
}

/// The server's answer to sign-up: a session, or a code to confirm the email first.
sealed class SignUpOutcome {
  const SignUpOutcome();
}

class SignedUp extends SignUpOutcome {
  const SignedUp(this.session);
  final Session session;
}

class ConfirmEmail extends SignUpOutcome {
  const ConfirmEmail(this.code);
  final EmailCode code;
}

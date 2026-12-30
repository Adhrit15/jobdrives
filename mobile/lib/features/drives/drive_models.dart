/// JSON models for drives, enrollments, messages and notifications. Shapes follow docs/api.md.
library;

T? _opt<T>(Object? v, T Function(Map<String, dynamic>) f) => v == null ? null : f(v as Map<String, dynamic>);
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) =>
    v == null ? const [] : (v as List).map((e) => f(e as Map<String, dynamic>)).toList();
DateTime _date(Object? v) => DateTime.parse(v as String);

class Named {
  const Named(this.code, this.name);
  final String code;
  final String name;
  factory Named.fromJson(Map<String, dynamic> j) => Named(j['code'] as String, j['name'] as String);
}

class Faq {
  const Faq(this.question, this.answer);
  final String question;
  final String answer;
  factory Faq.fromJson(Map<String, dynamic> j) => Faq(j['question'] as String, j['answer'] as String);
  Map<String, dynamic> toJson() => {'question': question, 'answer': answer};
}

class DriveRole {
  const DriveRole({
    required this.id,
    required this.name,
    required this.description,
    required this.openings,
    required this.minExperienceMonths,
    required this.minPct,
    required this.degrees,
    required this.branches,
    required this.batchYears,
    required this.requiredSkills,
    required this.preferredSkills,
  });

  final String id;
  final String name;
  final String description;
  final int openings;
  final int minExperienceMonths;
  final double? minPct;
  final List<Named> degrees;
  final List<Named> branches;
  final List<int> batchYears;
  final List<Named> requiredSkills;
  final List<Named> preferredSkills;

  factory DriveRole.fromJson(Map<String, dynamic> j) => DriveRole(
    id: j['id'] as String,
    name: j['name'] as String,
    description: (j['description'] as String?) ?? '',
    openings: (j['openings'] as num).toInt(),
    minExperienceMonths: (j['minExperienceMonths'] as num).toInt(),
    minPct: (j['minPct'] as num?)?.toDouble(),
    degrees: _list(j['degrees'], Named.fromJson),
    branches: _list(j['branches'], Named.fromJson),
    batchYears: ((j['batchYears'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
    requiredSkills: _list(j['requiredSkills'], Named.fromJson),
    preferredSkills: _list(j['preferredSkills'], Named.fromJson),
  );
}

const employmentTypes = {
  'FULL_TIME': 'Full-time',
  'PART_TIME': 'Part-time',
  'INTERNSHIP': 'Internship',
  'CONTRACT': 'Contract',
};
const workModes = {'ONSITE': 'On site', 'HYBRID': 'Hybrid', 'REMOTE': 'Remote'};

/// Which postings a list shows.
enum PostingFilter {
  all('All'),
  drives('Walk-in drives'),
  jobs('Jobs');

  const PostingFilter(this.label);
  final String label;

  bool accepts(Drive d) => this == all || d.isJob == (this == jobs);
}

class Drive {
  const Drive({
    required this.id,
    required this.companyName,
    required this.title,
    required this.description,
    required this.venueName,
    required this.venueAddress,
    required this.venueCity,
    required this.venueCityName,
    required this.date,
    required this.startTime,
    required this.reportingTime,
    required this.endTime,
    required this.slotSize,
    required this.enrollmentCap,
    required this.approvalMode,
    required this.status,
    required this.closeReason,
    required this.activeCount,
    required this.slotsLeft,
    required this.roles,
    required this.faqs,
    this.whatToBring = '',
    this.selectionProcess = '',
    this.contactNote = '',
    this.mapUrl,
    this.resultsPublishedAt,
    this.kind = 'DRIVE',
    this.employmentType,
    this.workMode,
    this.salary = '',
  });

  final String id;
  final String companyName;
  final String title;
  final String description;
  final String venueName;
  final String venueAddress;
  final String venueCity;
  final String venueCityName;
  final DateTime date;

  /// "HH:mm:ss" in the drive's time zone (India).
  final String startTime;
  final String reportingTime;

  /// When interviews end; the day from [startTime] to here is split into slots of [slotSize] people.
  final String endTime;
  final int slotSize;
  final int enrollmentCap;
  final String approvalMode;
  final String status;
  final String? closeReason;
  final int activeCount;
  final int slotsLeft;
  final List<DriveRole> roles;
  final List<Faq> faqs;

  /// What candidates need to know before the day (D-74). Empty when not given.
  final String whatToBring;
  final String selectionProcess;
  final String contactNote;
  final String? mapUrl;

  /// Set once the recruiter publishes results to candidates (D-73).
  final DateTime? resultsPublishedAt;

  /// DRIVE (walk-in) or JOB: an opening people just apply to (D-84). For a job, [date] is the last
  /// day to apply, there is one role, and the venue, times and seats mean nothing.
  final String kind;
  final String? employmentType;
  final String? workMode;
  final String salary;

  bool get isJob => kind == 'JOB';

  /// "Full-time · Hybrid, Bengaluru"
  String get jobLine {
    final type = employmentTypes[employmentType] ?? 'Job';
    return switch (workMode) {
      'REMOTE' => '$type · Remote',
      'HYBRID' => '$type · Hybrid, $venueCityName',
      _ => '$type · $venueCityName',
    };
  }

  bool get resultsPublished => resultsPublishedAt != null;

  bool get isOpen => status == 'OPEN';
  bool get isDraft => status == 'DRAFT';
  bool get isFull => !isJob && slotsLeft == 0 && (isOpen || closeReason == 'CAP_REACHED');
  bool get manualApproval => approvalMode == 'MANUAL';

  DriveRole? role(String id) {
    for (final r in roles) {
      if (r.id == id) return r;
    }
    return null;
  }

  Drive withCounts({required String status, String? closeReason, required int activeCount, required int slotsLeft}) =>
      Drive(
        id: id,
        companyName: companyName,
        title: title,
        description: description,
        venueName: venueName,
        venueAddress: venueAddress,
        venueCity: venueCity,
        venueCityName: venueCityName,
        date: date,
        startTime: startTime,
        reportingTime: reportingTime,
        endTime: endTime,
        slotSize: slotSize,
        enrollmentCap: enrollmentCap,
        approvalMode: approvalMode,
        status: status,
        closeReason: closeReason,
        activeCount: activeCount,
        slotsLeft: slotsLeft,
        roles: roles,
        faqs: faqs,
        whatToBring: whatToBring,
        selectionProcess: selectionProcess,
        contactNote: contactNote,
        mapUrl: mapUrl,
        resultsPublishedAt: resultsPublishedAt,
        kind: kind,
        employmentType: employmentType,
        workMode: workMode,
        salary: salary,
      );

  factory Drive.fromJson(Map<String, dynamic> j) => Drive(
    id: j['id'] as String,
    companyName: (j['companyName'] as String?) ?? '',
    title: j['title'] as String,
    description: j['description'] as String,
    venueName: j['venueName'] as String,
    venueAddress: j['venueAddress'] as String,
    venueCity: j['venueCity'] as String,
    venueCityName: (j['venueCityName'] as String?) ?? j['venueCity'] as String,
    date: DateTime.parse(j['date'] as String),
    startTime: j['startTime'] as String,
    reportingTime: j['reportingTime'] as String,
    endTime: (j['endTime'] as String?) ?? '17:00:00',
    slotSize: (j['slotSize'] as num?)?.toInt() ?? 10,
    enrollmentCap: (j['enrollmentCap'] as num).toInt(),
    approvalMode: j['approvalMode'] as String,
    status: j['status'] as String,
    closeReason: j['closeReason'] as String?,
    activeCount: (j['activeCount'] as num).toInt(),
    slotsLeft: (j['slotsLeft'] as num).toInt(),
    roles: _list(j['roles'], DriveRole.fromJson),
    faqs: _list(j['faqs'], Faq.fromJson),
    whatToBring: (j['whatToBring'] as String?) ?? '',
    selectionProcess: (j['selectionProcess'] as String?) ?? '',
    contactNote: (j['contactNote'] as String?) ?? '',
    mapUrl: j['mapUrl'] as String?,
    resultsPublishedAt: j['resultsPublishedAt'] == null ? null : DateTime.parse(j['resultsPublishedAt'] as String),
    kind: (j['kind'] as String?) ?? 'DRIVE',
    employmentType: j['employmentType'] as String?,
    workMode: j['workMode'] as String?,
    salary: (j['salary'] as String?) ?? '',
  );
}

class Match {
  const Match({
    required this.score,
    required this.requiredPct,
    required this.preferredPct,
    required this.experiencePct,
    required this.keywordPct,
    required this.matchedSkills,
    required this.missingRequired,
    required this.missingPreferred,
  });

  final int score;
  final int requiredPct;
  final int preferredPct;
  final int experiencePct;
  final int keywordPct;
  final List<Named> matchedSkills;
  final List<Named> missingRequired;
  final List<Named> missingPreferred;

  factory Match.fromJson(Map<String, dynamic> j) => Match(
    score: (j['score'] as num).toInt(),
    requiredPct: (j['requiredPct'] as num).toInt(),
    preferredPct: (j['preferredPct'] as num).toInt(),
    experiencePct: (j['experiencePct'] as num).toInt(),
    keywordPct: (j['keywordPct'] as num).toInt(),
    matchedSkills: _list(j['matchedSkills'], Named.fromJson),
    missingRequired: _list(j['missingRequired'], Named.fromJson),
    missingPreferred: _list(j['missingPreferred'], Named.fromJson),
  );
}

class RoleFit {
  const RoleFit(this.roleId, this.eligible, this.reasons, this.match);
  final String roleId;
  final bool eligible;
  final List<String> reasons;
  final Match? match;

  factory RoleFit.fromJson(Map<String, dynamic> j) => RoleFit(
    j['roleId'] as String,
    j['eligible'] as bool,
    ((j['reasons'] as List?) ?? const []).cast<String>(),
    _opt(j['match'], Match.fromJson),
  );
}

/// The interview slot an active enrollment holds (D-70). Times are "HH:mm:ss" in India time.
class InterviewSlot {
  const InterviewSlot(this.id, this.number, this.startTime, this.endTime);
  final String id;
  final int number;
  final String startTime;
  final String endTime;

  /// "10:00 am – 10:42 am"
  String get label => '${formatTime(startTime)} – ${formatTime(endTime)}';

  factory InterviewSlot.fromJson(Map<String, dynamic> j) =>
      InterviewSlot(j['id'] as String, (j['number'] as num).toInt(), j['startTime'] as String, j['endTime'] as String);
}

/// A slot as the recruiter manages it, with how many candidates it holds.
class SlotInfo {
  const SlotInfo(this.id, this.number, this.startTime, this.endTime, this.capacity, this.filled);
  final String id;
  final int number;
  final String startTime;
  final String endTime;
  final int capacity;
  final int filled;

  String get label => '${formatTime(startTime)} – ${formatTime(endTime)}';
  bool get overfull => filled > capacity;

  factory SlotInfo.fromJson(Map<String, dynamic> j) => SlotInfo(
    j['id'] as String,
    (j['number'] as num).toInt(),
    j['startTime'] as String,
    j['endTime'] as String,
    (j['capacity'] as num).toInt(),
    (j['filled'] as num).toInt(),
  );
}

class MyEnrollment {
  const MyEnrollment(
    this.id,
    this.roleId,
    this.roleName,
    this.status,
    this.waitlistPosition,
    this.reconfirmationDue, [
    this.slot,
    this.tokenNo,
    this.checkedIn = false,
    this.result,
    this.resultNote,
  ]);
  final String id;
  final String roleId;
  final String roleName;
  final String status;
  final int? waitlistPosition;
  final bool reconfirmationDue;
  final InterviewSlot? slot;

  /// Shown at the desk on the day.
  final int? tokenNo;
  final bool checkedIn;

  /// SELECTED, ON_HOLD or NOT_SELECTED, once results are published.
  final String? result;
  final String? resultNote;

  bool get isActive => const {'PENDING', 'CONFIRMED', 'WAITLISTED'}.contains(status);

  factory MyEnrollment.fromJson(Map<String, dynamic> j) => MyEnrollment(
    j['id'] as String,
    j['roleId'] as String,
    j['roleName'] as String,
    j['status'] as String,
    (j['waitlistPosition'] as num?)?.toInt(),
    (j['reconfirmationDue'] as bool?) ?? false,
    _opt(j['slot'], InterviewSlot.fromJson),
    (j['tokenNo'] as num?)?.toInt(),
    (j['checkedIn'] as bool?) ?? false,
    j['result'] as String?,
    j['resultNote'] as String?,
  );
}

class SeekerDrive {
  const SeekerDrive(this.drive, this.fits, this.bestScore, this.eligibleForAny, this.myEnrollment);
  final Drive drive;
  final List<RoleFit> fits;
  final int? bestScore;
  final bool eligibleForAny;
  final MyEnrollment? myEnrollment;

  RoleFit? fit(String roleId) {
    for (final f in fits) {
      if (f.roleId == roleId) return f;
    }
    return null;
  }

  factory SeekerDrive.fromJson(Map<String, dynamic> j) => SeekerDrive(
    Drive.fromJson(j['drive'] as Map<String, dynamic>),
    _list(j['fits'], RoleFit.fromJson),
    (j['bestScore'] as num?)?.toInt(),
    j['eligibleForAny'] as bool,
    _opt(j['myEnrollment'], MyEnrollment.fromJson),
  );
}

class Browse {
  const Browse(this.hasCv, this.drives);
  final bool hasCv;
  final List<SeekerDrive> drives;
  factory Browse.fromJson(Map<String, dynamic> j) =>
      Browse(j['hasCv'] as bool, _list(j['drives'], SeekerDrive.fromJson));
}

class BrowseFilters {
  const BrowseFilters({this.query = '', this.city, this.eligibleOnly = false, this.sortByDate = false});
  final String query;
  final String? city;
  final bool eligibleOnly;
  final bool sortByDate;

  BrowseFilters copyWith({String? query, String? city, bool clearCity = false, bool? eligibleOnly, bool? sortByDate}) =>
      BrowseFilters(
        query: query ?? this.query,
        city: clearCity ? null : (city ?? this.city),
        eligibleOnly: eligibleOnly ?? this.eligibleOnly,
        sortByDate: sortByDate ?? this.sortByDate,
      );

  Map<String, dynamic> toQuery() => {
    if (query.trim().isNotEmpty) 'role': query.trim(),
    if (city != null) 'city': city,
    if (eligibleOnly) 'eligibleOnly': 'true',
    'sort': sortByDate ? 'date' : 'match',
    'kind': 'ALL',
  };

  @override
  bool operator ==(Object other) =>
      other is BrowseFilters &&
      other.query == query &&
      other.city == city &&
      other.eligibleOnly == eligibleOnly &&
      other.sortByDate == sortByDate;

  @override
  int get hashCode => Object.hash(query, city, eligibleOnly, sortByDate);
}

class MineEnrollment {
  const MineEnrollment({
    required this.id,
    required this.status,
    required this.roleName,
    required this.waitlistPosition,
    required this.reconfirmationDue,
    required this.withdrawReason,
    required this.drive,
    this.slot,
    this.tokenNo,
    this.checkedIn = false,
    this.result,
    this.resultNote,
  });

  final String id;
  final String status;
  final String roleName;
  final int? waitlistPosition;
  final bool reconfirmationDue;
  final String? withdrawReason;
  final Drive drive;
  final InterviewSlot? slot;
  final int? tokenNo;
  final bool checkedIn;
  final String? result;
  final String? resultNote;

  factory MineEnrollment.fromJson(Map<String, dynamic> j) => MineEnrollment(
    id: j['id'] as String,
    status: j['status'] as String,
    roleName: j['roleName'] as String,
    waitlistPosition: (j['waitlistPosition'] as num?)?.toInt(),
    reconfirmationDue: (j['reconfirmationDue'] as bool?) ?? false,
    withdrawReason: j['withdrawReason'] as String?,
    drive: Drive.fromJson(j['drive'] as Map<String, dynamic>),
    slot: _opt(j['slot'], InterviewSlot.fromJson),
    tokenNo: (j['tokenNo'] as num?)?.toInt(),
    checkedIn: (j['checkedIn'] as bool?) ?? false,
    result: j['result'] as String?,
    resultNote: j['resultNote'] as String?,
  );
}

class EnrolleeProfile {
  const EnrolleeProfile({
    required this.name,
    required this.degree,
    required this.branch,
    required this.batchYear,
    required this.aggregatePct,
    required this.city,
    required this.experienceMonths,
    required this.experienceSummary,
    required this.skills,
    required this.hasCv,
  });

  final String name;
  final String degree;
  final String branch;
  final int batchYear;
  final double aggregatePct;
  final String city;
  final int experienceMonths;
  final String? experienceSummary;
  final List<Named> skills;
  final bool hasCv;

  factory EnrolleeProfile.fromJson(Map<String, dynamic> j) => EnrolleeProfile(
    name: j['name'] as String,
    degree: j['degree'] as String,
    branch: j['branch'] as String,
    batchYear: (j['batchYear'] as num).toInt(),
    aggregatePct: (j['aggregatePct'] as num).toDouble(),
    city: j['city'] as String,
    experienceMonths: (j['experienceMonths'] as num).toInt(),
    experienceSummary: j['experienceSummary'] as String?,
    skills: _list(j['skills'], Named.fromJson),
    hasCv: j['hasCv'] as bool,
  );
}

class Enrollee {
  const Enrollee({
    required this.id,
    required this.roleId,
    required this.roleName,
    required this.status,
    required this.enrolledAt,
    required this.matchScore,
    required this.scoreOverride,
    required this.overrideReason,
    required this.shortlisted,
    required this.reconfirmationRequested,
    required this.reconfirmed,
    required this.waitlistPosition,
    required this.unreadMessages,
    required this.seeker,
    this.slot,
    this.day = const DriveDay(),
  });

  final String id;
  final String roleId;
  final String roleName;
  final String status;
  final DateTime enrolledAt;
  final int? matchScore;
  final int? scoreOverride;
  final String? overrideReason;
  final bool shortlisted;
  final bool reconfirmationRequested;
  final bool reconfirmed;
  final int? waitlistPosition;
  final int unreadMessages;
  final EnrolleeProfile? seeker;
  final InterviewSlot? slot;
  final DriveDay day;

  int? get effectiveScore => scoreOverride ?? matchScore;

  factory Enrollee.fromJson(Map<String, dynamic> j) => Enrollee(
    id: j['id'] as String,
    roleId: j['roleId'] as String,
    roleName: j['roleName'] as String,
    status: j['status'] as String,
    enrolledAt: _date(j['enrolledAt']),
    matchScore: (j['matchScore'] as num?)?.toInt(),
    scoreOverride: (j['scoreOverride'] as num?)?.toInt(),
    overrideReason: j['overrideReason'] as String?,
    shortlisted: (j['shortlisted'] as bool?) ?? false,
    reconfirmationRequested: (j['reconfirmationRequested'] as bool?) ?? false,
    reconfirmed: (j['reconfirmed'] as bool?) ?? false,
    waitlistPosition: (j['waitlistPosition'] as num?)?.toInt(),
    unreadMessages: (j['unreadMessages'] as num?)?.toInt() ?? 0,
    seeker: _opt(j['seeker'], EnrolleeProfile.fromJson),
    slot: _opt(j['slot'], InterviewSlot.fromJson),
    day: _opt(j['day'], DriveDay.fromJson) ?? const DriveDay(),
  );
}

/// The recruiter's record of a candidate on the day (D-73).
class DriveDay {
  const DriveDay({this.tokenNo, this.checkedInAt, this.rating, this.panelNote, this.outcome, this.outcomeNote});

  final int? tokenNo;
  final DateTime? checkedInAt;

  /// 1 to 5.
  final int? rating;
  final String? panelNote;

  /// SELECTED, ON_HOLD or NOT_SELECTED.
  final String? outcome;
  final String? outcomeNote;

  bool get checkedIn => checkedInAt != null;

  factory DriveDay.fromJson(Map<String, dynamic> j) => DriveDay(
    tokenNo: (j['tokenNo'] as num?)?.toInt(),
    checkedInAt: j['checkedInAt'] == null ? null : DateTime.parse(j['checkedInAt'] as String),
    rating: (j['rating'] as num?)?.toInt(),
    panelNote: j['panelNote'] as String?,
    outcome: j['outcome'] as String?,
    outcomeNote: j['outcomeNote'] as String?,
  );
}

/// How a drive went, role by role, and who was selected.
class DriveResults {
  const DriveResults({this.publishedAt, required this.pendingDecisions, required this.roles, required this.selected});

  final DateTime? publishedAt;

  /// Candidates who came but have no outcome yet.
  final int pendingDecisions;
  final List<RoleResult> roles;
  final List<SelectedCandidate> selected;

  factory DriveResults.fromJson(Map<String, dynamic> j) => DriveResults(
    publishedAt: j['publishedAt'] == null ? null : DateTime.parse(j['publishedAt'] as String),
    pendingDecisions: (j['pendingDecisions'] as num).toInt(),
    roles: _list(j['roles'], RoleResult.fromJson),
    selected: _list(j['selected'], SelectedCandidate.fromJson),
  );
}

class RoleResult {
  const RoleResult(
    this.roleName,
    this.openings,
    this.confirmed,
    this.checkedIn,
    this.selected,
    this.onHold,
    this.notSelected,
  );

  final String roleName;
  final int openings;
  final int confirmed;
  final int checkedIn;
  final int selected;
  final int onHold;
  final int notSelected;

  factory RoleResult.fromJson(Map<String, dynamic> j) => RoleResult(
    j['roleName'] as String,
    (j['openings'] as num).toInt(),
    (j['confirmed'] as num).toInt(),
    (j['checkedIn'] as num).toInt(),
    (j['selected'] as num).toInt(),
    (j['onHold'] as num).toInt(),
    (j['notSelected'] as num).toInt(),
  );
}

class SelectedCandidate {
  const SelectedCandidate(this.tokenNo, this.name, this.roleName, this.rating, this.note);

  final int tokenNo;
  final String name;
  final String roleName;
  final int? rating;
  final String? note;

  factory SelectedCandidate.fromJson(Map<String, dynamic> j) => SelectedCandidate(
    (j['tokenNo'] as num).toInt(),
    j['name'] as String,
    j['roleName'] as String,
    (j['rating'] as num?)?.toInt(),
    j['note'] as String?,
  );
}

/// Outcome labels shared by recruiter and seeker screens.
String outcomeLabel(String? outcome) => switch (outcome) {
  'SELECTED' => 'Selected',
  'ON_HOLD' => 'On hold',
  'NOT_SELECTED' => 'Not selected',
  _ => 'No decision',
};

class Roster {
  const Roster(this.drive, this.enrollees);
  final Drive drive;
  final List<Enrollee> enrollees;

  factory Roster.fromJson(Map<String, dynamic> j) =>
      Roster(Drive.fromJson(j['drive'] as Map<String, dynamic>), _list(j['enrollees'], Enrollee.fromJson));

  /// Applies a live update: replaces (or adds) the changed row and refreshes the counts.
  Roster apply(LiveUpdate u) {
    final list = [...enrollees];
    final e = u.enrollee;
    if (e != null) {
      final i = list.indexWhere((x) => x.id == e.id);
      if (i >= 0) {
        list[i] = e;
      } else {
        list.add(e);
      }
    }
    return Roster(
      drive.withCounts(
        status: u.driveStatus,
        closeReason: u.closeReason,
        activeCount: u.activeCount,
        slotsLeft: u.slotsLeft,
      ),
      list,
    );
  }

  int count(String status) => enrollees.where((e) => e.status == status).length;
}

class LiveUpdate {
  const LiveUpdate(this.enrollee, this.driveStatus, this.closeReason, this.activeCount, this.slotsLeft);
  final Enrollee? enrollee;
  final String driveStatus;
  final String? closeReason;
  final int activeCount;
  final int slotsLeft;

  factory LiveUpdate.fromJson(Map<String, dynamic> j) => LiveUpdate(
    _opt(j['enrollee'], Enrollee.fromJson),
    j['driveStatus'] as String,
    j['closeReason'] as String?,
    (j['activeCount'] as num).toInt(),
    (j['slotsLeft'] as num).toInt(),
  );
}

class Announcement {
  const Announcement(this.id, this.body, this.createdAt);
  final String id;
  final String body;
  final DateTime createdAt;
  factory Announcement.fromJson(Map<String, dynamic> j) =>
      Announcement(j['id'] as String, j['body'] as String, _date(j['createdAt']));
}

class ThreadMessage {
  const ThreadMessage(this.id, this.senderRole, this.body, this.createdAt, this.mine);
  final String id;
  final String senderRole;
  final String body;
  final DateTime createdAt;
  final bool mine;
  factory ThreadMessage.fromJson(Map<String, dynamic> j) => ThreadMessage(
    j['id'] as String,
    j['senderRole'] as String,
    j['body'] as String,
    _date(j['createdAt']),
    j['mine'] as bool,
  );
}

class MessageThread {
  const MessageThread(
    this.enrollmentId,
    this.driveTitle,
    this.roleName,
    this.seekerName,
    this.status,
    this.messages, {
    this.job = false,
  });
  final String enrollmentId;
  final String driveTitle;
  final String roleName;
  final String? seekerName;
  final String status;
  final List<ThreadMessage> messages;
  final bool job;
  factory MessageThread.fromJson(Map<String, dynamic> j) => MessageThread(
    j['enrollmentId'] as String,
    j['driveTitle'] as String,
    j['roleName'] as String,
    j['seekerName'] as String?,
    j['status'] as String,
    _list(j['messages'], ThreadMessage.fromJson),
    job: (j['job'] as bool?) ?? false,
  );
}

class Notice {
  const Notice(this.id, this.kind, this.title, this.body, this.driveId, this.enrollmentId, this.createdAt, this.read);
  final String id;
  final String kind;
  final String title;
  final String body;
  final String? driveId;
  final String? enrollmentId;
  final DateTime createdAt;
  final bool read;
  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
    j['id'] as String,
    j['kind'] as String,
    j['title'] as String,
    j['body'] as String,
    j['driveId'] as String?,
    j['enrollmentId'] as String?,
    _date(j['createdAt']),
    j['read'] as bool,
  );
}

class Inbox {
  const Inbox(this.items, this.unread);
  final List<Notice> items;
  final int unread;
  factory Inbox.fromJson(Map<String, dynamic> j) =>
      Inbox(_list(j['items'], Notice.fromJson), (j['unread'] as num).toInt());
}

// ---------------------------------------------------------------- display helpers

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Mon 14 Dec 2026"
String formatDate(DateTime d) => '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}';

/// "09:00:00" -> "9:00 am"
String formatTime(String hhmmss) {
  final parts = hhmmss.split(':');
  final h = int.parse(parts[0]);
  final m = parts[1];
  final suffix = h < 12 ? 'am' : 'pm';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$m $suffix';
}

String formatWhen(DateTime t) {
  final l = t.toLocal();
  final hh = l.hour.toString().padLeft(2, '0');
  final mm = l.minute.toString().padLeft(2, '0');
  return '${l.day} ${_months[l.month - 1]}, $hh:$mm';
}

String statusLabel(String status) => switch (status) {
  'CONFIRMED' => 'Confirmed',
  'PENDING' => 'Awaiting approval',
  'WAITLISTED' => 'Waitlisted',
  'REJECTED' => 'Not accepted',
  'WITHDRAWN' => 'Withdrawn',
  'OPEN' => 'Open',
  'CLOSED' => 'Closed',
  'DRAFT' => 'Draft',
  _ => status,
};

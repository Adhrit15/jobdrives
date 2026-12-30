import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:jobdrive/features/drives/drive_api.dart';
import 'package:jobdrive/features/drives/drive_models.dart';
import 'package:jobdrive/features/drives/live_roster.dart';

import 'fakes.dart' show apiError;

DriveRole sampleRole(String id, String name, {double? minPct, List<Named> required = const [Named('JAVA', 'Java')]}) =>
    DriveRole(
      id: id,
      name: name,
      description: '',
      openings: 5,
      minExperienceMonths: 0,
      minPct: minPct,
      degrees: const [],
      branches: const [],
      batchYears: const [],
      requiredSkills: required,
      preferredSkills: const [Named('SPRING', 'Spring')],
    );

Drive sampleDrive({
  String id = 'd1',
  String status = 'OPEN',
  String? closeReason,
  int cap = 100,
  int active = 40,
  String approvalMode = 'AUTO',
  List<DriveRole>? roles,
}) => Drive(
  id: id,
  companyName: 'Wipro',
  title: 'Wipro walk-in drive',
  description: 'Walk-in for Java developers and support.',
  venueName: 'Wipro EC Campus',
  venueAddress: 'Doddakannelli, Sarjapur Road',
  venueCity: 'BENGALURU',
  venueCityName: 'Bengaluru',
  date: DateTime(2026, 12, 14),
  startTime: '10:00:00',
  reportingTime: '09:00:00',
  endTime: '17:00:00',
  slotSize: 10,
  enrollmentCap: cap,
  approvalMode: approvalMode,
  status: status,
  closeReason: closeReason,
  activeCount: active,
  slotsLeft: cap - active,
  roles: roles ?? [sampleRole('r1', 'Java Developer'), sampleRole('r2', 'Technical Support', minPct: 80)],
  faqs: const [Faq('What should I bring?', 'Two copies of your CV and an ID.')],
);

/// A job opening (D-84), as the server sends it.
Drive sampleJob({String id = 'j1', String status = 'OPEN', String? closeReason, int active = 1}) => Drive(
  id: id,
  companyName: 'BhaskyITSolutions',
  title: 'Backend Developer',
  description: 'Build Java services with a small team.',
  venueName: '',
  venueAddress: '',
  venueCity: 'BENGALURU',
  venueCityName: 'Bengaluru',
  date: DateTime(2027, 1, 20),
  startTime: '23:59:00',
  reportingTime: '23:59:00',
  endTime: '23:59:00',
  slotSize: 10,
  enrollmentCap: 5000,
  approvalMode: 'MANUAL',
  status: status,
  closeReason: closeReason,
  activeCount: active,
  slotsLeft: 5000 - active,
  roles: [sampleRole('r1', 'Backend Developer')],
  faqs: const [],
  kind: 'JOB',
  employmentType: 'FULL_TIME',
  workMode: 'HYBRID',
  salary: '6 to 9 LPA',
);

const sampleMatch = Match(
  score: 82,
  requiredPct: 100,
  preferredPct: 0,
  experiencePct: 100,
  keywordPct: 50,
  matchedSkills: [Named('JAVA', 'Java')],
  missingRequired: [],
  missingPreferred: [Named('SPRING', 'Spring')],
);

class FakeSeekerDriveApi implements SeekerDriveApi {
  FakeSeekerDriveApi({this.hasCv = true});

  bool hasCv;
  Drive drive_ = sampleDrive();
  MyEnrollment? mine;
  final List<(String, String)> enrolled = [];
  final List<String> posted = [];
  Object? nextError;

  SeekerDrive _current() => SeekerDrive(
    drive_,
    [
      RoleFit('r1', true, const [], hasCv ? sampleMatch : null),
      RoleFit('r2', false, const ['This role needs at least 80% aggregate. You have 72.5%.'], null),
    ],
    hasCv ? 82 : null,
    true,
    mine,
  );

  @override
  Future<Browse> browse(BrowseFilters filters) async => Browse(hasCv, [_current()]);

  @override
  Future<SeekerDrive> drive(String id) async => _current();

  @override
  Future<SeekerDrive> enroll(String driveId, String roleId) async {
    final e = nextError;
    nextError = null;
    if (e != null) throw e;
    enrolled.add((driveId, roleId));
    mine = MyEnrollment(
      'e1',
      roleId,
      'Java Developer',
      drive_.manualApproval ? 'PENDING' : 'CONFIRMED',
      null,
      false,
      const InterviewSlot('s1', 1, '10:00:00', '10:42:00'),
    );
    drive_ = drive_.withCounts(status: 'OPEN', activeCount: drive_.activeCount + 1, slotsLeft: drive_.slotsLeft - 1);
    return _current();
  }

  @override
  Future<SeekerDrive> joinWaitlist(String driveId, String roleId) async {
    mine = MyEnrollment('e1', roleId, 'Java Developer', 'WAITLISTED', 1, false);
    return _current();
  }

  @override
  Future<List<MineEnrollment>> myEnrollments() async => [
    if (mine != null)
      MineEnrollment(
        id: mine!.id,
        status: mine!.status,
        roleName: mine!.roleName,
        waitlistPosition: mine!.waitlistPosition,
        reconfirmationDue: mine!.reconfirmationDue,
        withdrawReason: null,
        drive: drive_,
        slot: mine!.slot,
      ),
  ];

  @override
  Future<void> withdraw(String enrollmentId) async =>
      mine = MyEnrollment(mine!.id, mine!.roleId, mine!.roleName, 'WITHDRAWN', null, false);

  @override
  Future<void> reconfirm(String enrollmentId) async =>
      mine = MyEnrollment(mine!.id, mine!.roleId, mine!.roleName, 'CONFIRMED', null, false);

  @override
  Future<List<Announcement>> announcements(String driveId) async =>
      mine == null ? const [] : [Announcement('a1', 'Report at 9:00 at Gate 2', DateTime(2026, 12, 10, 10))];

  @override
  Future<MessageThread> thread(String enrollmentId) async => MessageThread(
    enrollmentId,
    drive_.title,
    'Java Developer',
    'Ravi Kumar',
    'CONFIRMED',
    [for (final (i, p) in posted.indexed) ThreadMessage('m$i', 'SEEKER', p, DateTime(2026, 12, 10), true)],
  );

  @override
  Future<MessageThread> post(String enrollmentId, String body) async {
    posted.add(body);
    return thread(enrollmentId);
  }
}

const sampleSlots = [
  SlotInfo('s1', 1, '10:00:00', '10:42:00', 10, 1),
  SlotInfo('s2', 2, '10:42:00', '11:24:00', 10, 0),
];

Enrollee sampleEnrollee(
  String id, {
  String status = 'CONFIRMED',
  String name = 'Ravi Kumar',
  int score = 82,
  InterviewSlot? slot = const InterviewSlot('s1', 1, '10:00:00', '10:42:00'),
  int token = 1,
}) => Enrollee(
  id: id,
  roleId: 'r1',
  roleName: 'Java Developer',
  status: status,
  enrolledAt: DateTime(2026, 12, 4, 10),
  matchScore: score,
  scoreOverride: null,
  overrideReason: null,
  shortlisted: false,
  reconfirmationRequested: false,
  reconfirmed: false,
  waitlistPosition: null,
  unreadMessages: 0,
  seeker: EnrolleeProfile(
    name: name,
    degree: 'B.Tech',
    branch: 'Computer Science and Engineering',
    batchYear: 2025,
    aggregatePct: 72.5,
    city: 'Pune',
    experienceMonths: 0,
    experienceSummary: null,
    skills: const [Named('JAVA', 'Java'), Named('SQL', 'SQL')],
    hasCv: true,
  ),
  slot: slot,
  day: DriveDay(tokenNo: token),
);

class FakeRecruiterApi implements RecruiterApi {
  final List<Drive> list = [sampleDrive()];
  final List<Map<String, dynamic>> created = [];
  late List<Enrollee> enrollees = [sampleEnrollee('e1')];
  final List<String> approved = [];
  final List<String> announced = [];
  Object? nextError;

  @override
  Future<List<Drive>> drives() async => list;

  @override
  Future<Drive> drive(String id) async => list.firstWhere((d) => d.id == id);

  @override
  Future<Drive> create(Map<String, dynamic> body) async {
    final e = nextError;
    nextError = null;
    if (e != null) throw e;
    created.add(body);
    final d = sampleDrive(id: 'new${created.length}', status: 'DRAFT', active: 0, cap: body['enrollmentCap'] as int);
    list.add(d);
    return d;
  }

  final List<Map<String, dynamic>> createdJobs = [];

  @override
  Future<Drive> createJob(Map<String, dynamic> body) async {
    createdJobs.add(body);
    final d = sampleJob(id: 'job${createdJobs.length}', status: 'DRAFT', active: 0);
    list.add(d);
    return d;
  }

  @override
  Future<Drive> updateJob(String id, Map<String, dynamic> body) async => drive(id);

  @override
  Future<Drive> update(String id, Map<String, dynamic> body) async => drive(id);

  Drive _set(String id, String status, [String? reason]) {
    final i = list.indexWhere((d) => d.id == id);
    final d = list[i];
    return list[i] = d.withCounts(
      status: status,
      closeReason: reason,
      activeCount: d.activeCount,
      slotsLeft: d.slotsLeft,
    );
  }

  @override
  Future<Drive> publish(String id) async => _set(id, 'OPEN');

  @override
  Future<Drive> close(String id) async => _set(id, 'CLOSED', 'MANUAL');

  @override
  Future<Drive> reopen(String id) async => _set(id, 'OPEN');

  @override
  Future<void> deleteDraft(String id) async => list.removeWhere((d) => d.id == id);

  @override
  Future<Roster> roster(String driveId) async => Roster(await drive(driveId), enrollees);

  Enrollee _with(String id, {String? status, bool? shortlisted, InterviewSlot? slot, DriveDay? day}) {
    final i = enrollees.indexWhere((e) => e.id == id);
    final e = enrollees[i];
    final n = Enrollee(
      id: e.id,
      roleId: e.roleId,
      roleName: e.roleName,
      status: status ?? e.status,
      enrolledAt: e.enrolledAt,
      matchScore: e.matchScore,
      scoreOverride: e.scoreOverride,
      overrideReason: e.overrideReason,
      shortlisted: shortlisted ?? e.shortlisted,
      reconfirmationRequested: e.reconfirmationRequested,
      reconfirmed: e.reconfirmed,
      waitlistPosition: e.waitlistPosition,
      unreadMessages: e.unreadMessages,
      seeker: e.seeker,
      slot: slot ?? e.slot,
      day: day ?? e.day,
    );
    enrollees = [...enrollees]..[i] = n;
    return n;
  }

  @override
  Future<Enrollee> approve(String id) async {
    approved.add(id);
    return _with(id, status: 'CONFIRMED');
  }

  @override
  Future<Enrollee> reject(String id) async => _with(id, status: 'REJECTED');

  @override
  Future<Enrollee> adjust(String id, {int? score, String? reason, bool? shortlisted, bool clear = false}) async =>
      _with(id, shortlisted: shortlisted);

  @override
  Future<Uri> cvUrl(String id) async => Uri.parse('https://storage.test/cv');

  @override
  Future<List<Announcement>> announcements(String driveId) async => [
    for (final (i, a) in announced.indexed) Announcement('a$i', a, DateTime(2026, 12, 10)),
  ];

  @override
  Future<Announcement> announce(String driveId, String body) async {
    announced.add(body);
    return Announcement('a', body, DateTime(2026, 12, 10));
  }

  @override
  Future<MessageThread> thread(String enrollmentId) async =>
      MessageThread(enrollmentId, 'Wipro walk-in drive', 'Java Developer', 'Ravi Kumar', 'CONFIRMED', const []);

  @override
  Future<MessageThread> post(String enrollmentId, String body) => thread(enrollmentId);

  List<SlotInfo> slotList = [...sampleSlots];
  final List<(String, String, String)> retimed = [];
  final List<(String, String)> moved = [];

  @override
  Future<List<SlotInfo>> slots(String driveId) async => slotList;

  @override
  Future<List<SlotInfo>> retimeSlot(String driveId, String slotId, String startTime, String endTime) async {
    retimed.add((slotId, startTime, endTime));
    slotList = [
      for (final s in slotList)
        s.id == slotId ? SlotInfo(s.id, s.number, '$startTime:00', '$endTime:00', s.capacity, s.filled) : s,
    ];
    return slotList;
  }

  final List<(String, bool)> checkIns = [];
  final List<String> assessed = [];
  int published = 0;

  @override
  Future<Enrollee> checkIn(String id, {required bool arrived}) async {
    checkIns.add((id, arrived));
    final e = enrollees.firstWhere((x) => x.id == id);
    return _with(
      id,
      day: DriveDay(
        tokenNo: e.day.tokenNo,
        checkedInAt: arrived ? DateTime(2026, 12, 10, 9) : null,
        rating: e.day.rating,
        panelNote: e.day.panelNote,
        outcome: e.day.outcome,
      ),
    );
  }

  @override
  Future<Enrollee> byToken(String driveId, int token) async {
    for (final e in enrollees) {
      if (e.day.tokenNo == token) return e;
    }
    throw apiError(404, 'TOKEN_NOT_FOUND', 'No candidate has token $token.');
  }

  @override
  Future<Enrollee> assess(
    String id, {
    int? rating,
    String? panelNote,
    String? outcome,
    String? outcomeNote,
    bool clearRating = false,
    bool clearOutcome = false,
  }) async {
    assessed.add('$id:$rating:$outcome');
    final e = enrollees.firstWhere((x) => x.id == id);
    return _with(
      id,
      day: DriveDay(
        tokenNo: e.day.tokenNo,
        checkedInAt: e.day.checkedInAt,
        rating: clearRating ? null : rating ?? e.day.rating,
        panelNote: panelNote ?? e.day.panelNote,
        outcome: clearOutcome ? null : outcome ?? e.day.outcome,
        outcomeNote: outcomeNote,
      ),
    );
  }

  DriveResults _results() => DriveResults(
    publishedAt: published > 0 ? DateTime(2026, 12, 10, 18) : null,
    pendingDecisions: enrollees.where((e) => e.day.checkedIn && e.day.outcome == null).length,
    roles: [
      RoleResult(
        'Java Developer',
        5,
        enrollees.where((e) => e.status == 'CONFIRMED').length,
        enrollees.where((e) => e.day.checkedIn).length,
        enrollees.where((e) => e.day.outcome == 'SELECTED').length,
        enrollees.where((e) => e.day.outcome == 'ON_HOLD').length,
        enrollees.where((e) => e.day.outcome == 'NOT_SELECTED').length,
      ),
    ],
    selected: [
      for (final e in enrollees)
        if (e.day.outcome == 'SELECTED')
          SelectedCandidate(e.day.tokenNo ?? 0, e.seeker?.name ?? '', e.roleName, e.day.rating, e.day.outcomeNote),
    ],
  );

  @override
  Future<DriveResults> results(String driveId) async => _results();

  @override
  Future<DriveResults> publishResults(String driveId) async {
    published++;
    return _results();
  }

  @override
  Future<List<int>> exportCsv(String driveId) async => 'token,name\n1,Ravi Kumar\n'.codeUnits;

  @override
  Future<List<SlotInfo>> moveToSlot(String enrollmentId, String slotId) async {
    moved.add((enrollmentId, slotId));
    final s = slotList.firstWhere((x) => x.id == slotId);
    _with(enrollmentId, slot: InterviewSlot(s.id, s.number, s.startTime, s.endTime));
    return slotList;
  }
}

class FakeNotificationApi implements NotificationApi {
  List<Notice> items = [];
  bool readAll = false;

  @override
  Future<Inbox> inbox() async => Inbox(items, readAll ? 0 : items.where((n) => !n.read).length);

  @override
  Future<void> markAllRead() async => readAll = true;
}

/// A live feed the test pushes updates into.
class FakeLive implements LiveConnection {
  final controller = StreamController<LiveUpdate>.broadcast();
  final _connected = ValueNotifier(true);
  bool closed = false;

  void push(LiveUpdate u) => controller.add(u);

  @override
  Stream<LiveUpdate> get updates => controller.stream;

  @override
  ValueListenable<bool> get connected => _connected;

  @override
  void close() {
    closed = true;
    controller.close();
  }
}

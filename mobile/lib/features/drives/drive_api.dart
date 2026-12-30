import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import 'drive_models.dart';

/// The seeker's side of drives, enrollments and messages.
abstract interface class SeekerDriveApi {
  Future<Browse> browse(BrowseFilters filters);
  Future<SeekerDrive> drive(String id);
  Future<SeekerDrive> enroll(String driveId, String roleId);
  Future<SeekerDrive> joinWaitlist(String driveId, String roleId);
  Future<List<MineEnrollment>> myEnrollments();
  Future<void> withdraw(String enrollmentId);
  Future<void> reconfirm(String enrollmentId);
  Future<List<Announcement>> announcements(String driveId);
  Future<MessageThread> thread(String enrollmentId);
  Future<MessageThread> post(String enrollmentId, String body);
}

/// The recruiter's side.
abstract interface class RecruiterApi {
  Future<List<Drive>> drives();
  Future<Drive> drive(String id);
  Future<Drive> create(Map<String, dynamic> body);
  Future<Drive> update(String id, Map<String, dynamic> body);

  /// Job openings (D-84). Everything after posting works like a drive.
  Future<Drive> createJob(Map<String, dynamic> body);
  Future<Drive> updateJob(String id, Map<String, dynamic> body);
  Future<Drive> publish(String id);
  Future<Drive> close(String id);
  Future<Drive> reopen(String id);
  Future<void> deleteDraft(String id);
  Future<Roster> roster(String driveId);
  Future<Enrollee> approve(String enrollmentId);
  Future<Enrollee> reject(String enrollmentId);
  Future<Enrollee> adjust(String enrollmentId, {int? score, String? reason, bool? shortlisted, bool clear = false});
  Future<Uri> cvUrl(String enrollmentId);

  /// The drive's interview slots (D-70).
  Future<List<SlotInfo>> slots(String driveId);

  /// Moves one slot to new "HH:mm" times; everyone in it is notified.
  Future<List<SlotInfo>> retimeSlot(String driveId, String slotId, String startTime, String endTime);

  /// Puts one candidate in another slot; they are notified.
  Future<List<SlotInfo>> moveToSlot(String enrollmentId, String slotId);
  Future<List<Announcement>> announcements(String driveId);
  Future<Announcement> announce(String driveId, String body);

  /// Drive day (D-73).
  Future<Enrollee> checkIn(String enrollmentId, {required bool arrived});
  Future<Enrollee> byToken(String driveId, int token);
  Future<Enrollee> assess(
    String enrollmentId, {
    int? rating,
    String? panelNote,
    String? outcome,
    String? outcomeNote,
    bool clearRating = false,
    bool clearOutcome = false,
  });
  Future<DriveResults> results(String driveId);
  Future<DriveResults> publishResults(String driveId);
  Future<List<int>> exportCsv(String driveId);
  Future<MessageThread> thread(String enrollmentId);
  Future<MessageThread> post(String enrollmentId, String body);
}

abstract interface class NotificationApi {
  Future<Inbox> inbox();
  Future<void> markAllRead();
}

Map<String, dynamic> _m(Response<dynamic> r) => r.data as Map<String, dynamic>;
List<T> _l<T>(Response<dynamic> r, T Function(Map<String, dynamic>) f) =>
    (r.data as List).map((e) => f(e as Map<String, dynamic>)).toList();

class DioSeekerDriveApi implements SeekerDriveApi {
  DioSeekerDriveApi(this._dio);
  final Dio _dio;

  @override
  Future<Browse> browse(BrowseFilters f) async =>
      Browse.fromJson(_m(await _dio.get('/api/v1/seeker/drives', queryParameters: f.toQuery())));

  @override
  Future<SeekerDrive> drive(String id) async => SeekerDrive.fromJson(_m(await _dio.get('/api/v1/seeker/drives/$id')));

  @override
  Future<SeekerDrive> enroll(String driveId, String roleId) async =>
      SeekerDrive.fromJson(_m(await _dio.post('/api/v1/seeker/drives/$driveId/enroll', data: {'roleId': roleId})));

  @override
  Future<SeekerDrive> joinWaitlist(String driveId, String roleId) async =>
      SeekerDrive.fromJson(_m(await _dio.post('/api/v1/seeker/drives/$driveId/waitlist', data: {'roleId': roleId})));

  @override
  Future<List<MineEnrollment>> myEnrollments() async =>
      _l(await _dio.get('/api/v1/seeker/enrollments'), MineEnrollment.fromJson);

  @override
  Future<void> withdraw(String id) => _dio.post<void>('/api/v1/seeker/enrollments/$id/withdraw');

  @override
  Future<void> reconfirm(String id) => _dio.post<void>('/api/v1/seeker/enrollments/$id/reconfirm');

  @override
  Future<List<Announcement>> announcements(String driveId) async =>
      _l(await _dio.get('/api/v1/seeker/drives/$driveId/announcements'), Announcement.fromJson);

  @override
  Future<MessageThread> thread(String id) async =>
      MessageThread.fromJson(_m(await _dio.get('/api/v1/seeker/enrollments/$id/messages')));

  @override
  Future<MessageThread> post(String id, String body) async =>
      MessageThread.fromJson(_m(await _dio.post('/api/v1/seeker/enrollments/$id/messages', data: {'body': body})));
}

class DioRecruiterApi implements RecruiterApi {
  DioRecruiterApi(this._dio);
  final Dio _dio;
  static const _base = '/api/v1/recruiter';

  @override
  Future<List<Drive>> drives() async => _l(await _dio.get('$_base/drives'), Drive.fromJson);

  @override
  Future<Drive> drive(String id) async => Drive.fromJson(_m(await _dio.get('$_base/drives/$id')));

  @override
  Future<Drive> create(Map<String, dynamic> body) async =>
      Drive.fromJson(_m(await _dio.post('$_base/drives', data: body)));

  @override
  Future<Drive> update(String id, Map<String, dynamic> body) async =>
      Drive.fromJson(_m(await _dio.put('$_base/drives/$id', data: body)));

  @override
  Future<Drive> createJob(Map<String, dynamic> body) async =>
      Drive.fromJson(_m(await _dio.post('$_base/jobs', data: body)));

  @override
  Future<Drive> updateJob(String id, Map<String, dynamic> body) async =>
      Drive.fromJson(_m(await _dio.put('$_base/jobs/$id', data: body)));

  @override
  Future<Drive> publish(String id) async => Drive.fromJson(_m(await _dio.post('$_base/drives/$id/publish')));

  @override
  Future<Drive> close(String id) async => Drive.fromJson(_m(await _dio.post('$_base/drives/$id/close')));

  @override
  Future<Drive> reopen(String id) async => Drive.fromJson(_m(await _dio.post('$_base/drives/$id/reopen')));

  @override
  Future<void> deleteDraft(String id) => _dio.delete<void>('$_base/drives/$id');

  @override
  Future<Roster> roster(String driveId) async =>
      Roster.fromJson(_m(await _dio.get('$_base/drives/$driveId/enrollments')));

  @override
  Future<Enrollee> approve(String id) async => Enrollee.fromJson(_m(await _dio.post('$_base/enrollments/$id/approve')));

  @override
  Future<Enrollee> reject(String id) async => Enrollee.fromJson(_m(await _dio.post('$_base/enrollments/$id/reject')));

  @override
  Future<Enrollee> adjust(String id, {int? score, String? reason, bool? shortlisted, bool clear = false}) async =>
      Enrollee.fromJson(
        _m(
          await _dio.patch(
            '$_base/enrollments/$id',
            data: {'scoreOverride': ?score, 'reason': ?reason, 'shortlisted': ?shortlisted, 'clearOverride': clear},
          ),
        ),
      );

  @override
  Future<Uri> cvUrl(String id) async => Uri.parse(_m(await _dio.get('$_base/enrollments/$id/cv-url'))['url'] as String);

  @override
  Future<List<Announcement>> announcements(String driveId) async =>
      _l(await _dio.get('$_base/drives/$driveId/announcements'), Announcement.fromJson);

  @override
  Future<Announcement> announce(String driveId, String body) async =>
      Announcement.fromJson(_m(await _dio.post('$_base/drives/$driveId/announcements', data: {'body': body})));

  @override
  Future<MessageThread> thread(String id) async =>
      MessageThread.fromJson(_m(await _dio.get('$_base/enrollments/$id/messages')));

  @override
  Future<MessageThread> post(String id, String body) async =>
      MessageThread.fromJson(_m(await _dio.post('$_base/enrollments/$id/messages', data: {'body': body})));

  @override
  Future<List<SlotInfo>> slots(String driveId) async =>
      _l(await _dio.get('$_base/drives/$driveId/slots'), SlotInfo.fromJson);

  @override
  Future<List<SlotInfo>> retimeSlot(String driveId, String slotId, String startTime, String endTime) async => _l(
    await _dio.put('$_base/drives/$driveId/slots/$slotId', data: {'startTime': startTime, 'endTime': endTime}),
    SlotInfo.fromJson,
  );

  @override
  Future<List<SlotInfo>> moveToSlot(String enrollmentId, String slotId) async =>
      _l(await _dio.put('$_base/enrollments/$enrollmentId/slot', data: {'slotId': slotId}), SlotInfo.fromJson);

  @override
  Future<Enrollee> checkIn(String id, {required bool arrived}) async =>
      Enrollee.fromJson(_m(await _dio.put('$_base/enrollments/$id/check-in', data: {'arrived': arrived})));

  @override
  Future<Enrollee> byToken(String driveId, int token) async =>
      Enrollee.fromJson(_m(await _dio.get('$_base/drives/$driveId/tokens/$token')));

  @override
  Future<Enrollee> assess(
    String id, {
    int? rating,
    String? panelNote,
    String? outcome,
    String? outcomeNote,
    bool clearRating = false,
    bool clearOutcome = false,
  }) async => Enrollee.fromJson(
    _m(
      await _dio.patch(
        '$_base/enrollments/$id/assessment',
        data: {
          'rating': ?rating,
          'panelNote': ?panelNote,
          'outcome': ?outcome,
          'outcomeNote': ?outcomeNote,
          'clearRating': clearRating,
          'clearOutcome': clearOutcome,
        },
      ),
    ),
  );

  @override
  Future<DriveResults> results(String driveId) async =>
      DriveResults.fromJson(_m(await _dio.get('$_base/drives/$driveId/results')));

  @override
  Future<DriveResults> publishResults(String driveId) async =>
      DriveResults.fromJson(_m(await _dio.post('$_base/drives/$driveId/results/publish')));

  @override
  Future<List<int>> exportCsv(String driveId) async {
    final res = await _dio.get<List<int>>(
      '$_base/drives/$driveId/export.csv',
      options: Options(responseType: ResponseType.bytes),
    );
    return res.data!;
  }
}

/// A published drive anyone can see, signed in or not (D-78).
Future<Drive> fetchPublicDrive(Dio dio, String id) async =>
    Drive.fromJson(_m(await dio.get('/api/v1/public/drives/$id')));

class DioNotificationApi implements NotificationApi {
  DioNotificationApi(this._dio);
  final Dio _dio;

  @override
  Future<Inbox> inbox() async => Inbox.fromJson(_m(await _dio.get('/api/v1/notifications')));

  @override
  Future<void> markAllRead() => _dio.post<void>('/api/v1/notifications/read');
}

final seekerDriveApiProvider = Provider<SeekerDriveApi>((ref) => DioSeekerDriveApi(ref.watch(dioProvider)));
final recruiterApiProvider = Provider<RecruiterApi>((ref) => DioRecruiterApi(ref.watch(dioProvider)));
final notificationApiProvider = Provider<NotificationApi>((ref) => DioNotificationApi(ref.watch(dioProvider)));

final browseFiltersProvider = NotifierProvider<BrowseFiltersNotifier, BrowseFilters>(BrowseFiltersNotifier.new);

class BrowseFiltersNotifier extends Notifier<BrowseFilters> {
  @override
  BrowseFilters build() => const BrowseFilters();

  void set(BrowseFilters f) => state = f;
}

final browseProvider = FutureProvider.autoDispose<Browse>(
  (ref) => ref.watch(seekerDriveApiProvider).browse(ref.watch(browseFiltersProvider)),
);
final seekerDriveProvider = FutureProvider.autoDispose.family<SeekerDrive, String>(
  (ref, id) => ref.watch(seekerDriveApiProvider).drive(id),
);
final myEnrollmentsProvider = FutureProvider.autoDispose<List<MineEnrollment>>(
  (ref) => ref.watch(seekerDriveApiProvider).myEnrollments(),
);
final seekerAnnouncementsProvider = FutureProvider.autoDispose.family<List<Announcement>, String>(
  (ref, id) => ref.watch(seekerDriveApiProvider).announcements(id),
);

final recruiterDrivesProvider = FutureProvider.autoDispose<List<Drive>>(
  (ref) => ref.watch(recruiterApiProvider).drives(),
);
final recruiterDriveProvider = FutureProvider.autoDispose.family<Drive, String>(
  (ref, id) => ref.watch(recruiterApiProvider).drive(id),
);
final recruiterAnnouncementsProvider = FutureProvider.autoDispose.family<List<Announcement>, String>(
  (ref, id) => ref.watch(recruiterApiProvider).announcements(id),
);

final driveResultsProvider = FutureProvider.autoDispose.family<DriveResults, String>(
  (ref, id) => ref.watch(recruiterApiProvider).results(id),
);

/// Open drives and jobs anyone can browse; [query] searches titles, companies and roles.
Future<List<Drive>> fetchPublicDrives(Dio dio, String query) async => _l(
  await dio.get('/api/v1/public/drives', queryParameters: {'kind': 'ALL', if (query.isNotEmpty) 'q': query}),
  Drive.fromJson,
);

final publicDrivesProvider = FutureProvider.autoDispose.family<List<Drive>, String>(
  (ref, query) => fetchPublicDrives(ref.watch(publicDioProvider), query),
);

final publicDriveProvider = FutureProvider.autoDispose.family<Drive, String>(
  (ref, id) => fetchPublicDrive(ref.watch(publicDioProvider), id),
);

final inboxProvider = FutureProvider.autoDispose<Inbox>((ref) => ref.watch(notificationApiProvider).inbox());

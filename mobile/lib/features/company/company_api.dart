import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';

/// A company recruiters can ask to join.
class DirectoryEntry {
  const DirectoryEntry({required this.id, required this.name, this.website});

  final String id;
  final String name;
  final String? website;

  factory DirectoryEntry.fromJson(Map<String, dynamic> j) =>
      DirectoryEntry(id: j['id'] as String, name: j['name'] as String, website: j['website'] as String?);
}

class Member {
  const Member({
    required this.userId,
    required this.name,
    this.email,
    this.jobTitle,
    required this.status,
    this.companyAdmin = false,
    this.requestedAt,
  });

  final String userId;
  final String name;
  final String? email;
  final String? jobTitle;

  /// PENDING or ACTIVE.
  final String status;
  final bool companyAdmin;
  final DateTime? requestedAt;

  bool get pending => status == 'PENDING';

  factory Member.fromJson(Map<String, dynamic> j) => Member(
    userId: j['userId'] as String,
    name: j['name'] as String,
    email: j['email'] as String?,
    jobTitle: j['jobTitle'] as String?,
    status: j['status'] as String,
    companyAdmin: j['companyAdmin'] as bool? ?? false,
    requestedAt: j['requestedAt'] == null ? null : DateTime.parse(j['requestedAt'] as String),
  );
}

class Team {
  const Team({required this.companyName, this.website, required this.members});

  final String companyName;
  final String? website;
  final List<Member> members;

  List<Member> get pending => members.where((m) => m.pending).toList();
  List<Member> get active => members.where((m) => !m.pending).toList();

  factory Team.fromJson(Map<String, dynamic> j) => Team(
    companyName: j['companyName'] as String,
    website: j['website'] as String?,
    members: [for (final m in j['members'] as List) Member.fromJson(m as Map<String, dynamic>)],
  );
}

/// The company's Google Drive copy of CVs (D-76).
class DriveStatus {
  const DriveStatus({
    required this.available,
    required this.connected,
    this.account,
    this.folderUrl,
    this.copied = 0,
    this.waiting = 0,
    this.failed = 0,
    this.lastError,
  });

  final bool available;
  final bool connected;
  final String? account;
  final String? folderUrl;
  final int copied;
  final int waiting;
  final int failed;
  final String? lastError;

  factory DriveStatus.fromJson(Map<String, dynamic> j) => DriveStatus(
    available: j['available'] as bool? ?? false,
    connected: j['connected'] as bool? ?? false,
    account: j['account'] as String?,
    folderUrl: j['folderUrl'] as String?,
    copied: (j['copied'] as num?)?.toInt() ?? 0,
    waiting: (j['waiting'] as num?)?.toInt() ?? 0,
    failed: (j['failed'] as num?)?.toInt() ?? 0,
    lastError: j['lastError'] as String?,
  );
}

/// APPROVE, REJECT, REMOVE, MAKE_ADMIN or REVOKE_ADMIN.
typedef MemberDecision = String;

abstract class CompanyApi {
  Future<List<DirectoryEntry>> directory(String query);
  Future<Membership> register({required String name, String? website, String? jobTitle});
  Future<Membership> join(String companyId, {String? jobTitle});
  Future<Membership> cancelRequest();
  Future<Team> team();
  Future<Team> updateWebsite(String website);
  Future<Member> decide(String userId, MemberDecision decision);
  Future<DriveStatus> driveStatus();
  Future<String> driveConnectUrl();
  Future<DriveStatus> driveDisconnect();
  Future<DriveStatus> driveCopyEarlier();
}

class DioCompanyApi implements CompanyApi {
  DioCompanyApi(this._dio);

  final Dio _dio;

  @override
  Future<List<DirectoryEntry>> directory(String query) async {
    final res = await _dio.get<List<dynamic>>('/api/v1/company/directory', queryParameters: {'q': query});
    return [for (final e in res.data!) DirectoryEntry.fromJson(e as Map<String, dynamic>)];
  }

  @override
  Future<Membership> register({required String name, String? website, String? jobTitle}) => _membership(
    () => _dio.post('/api/v1/company/register', data: {'name': name, 'website': website, 'jobTitle': jobTitle}),
  );

  @override
  Future<Membership> join(String companyId, {String? jobTitle}) =>
      _membership(() => _dio.post('/api/v1/company/join', data: {'companyId': companyId, 'jobTitle': jobTitle}));

  @override
  Future<Membership> cancelRequest() => _membership(() => _dio.delete('/api/v1/company/request'));

  @override
  Future<Team> team() async => Team.fromJson((await _dio.get<Map<String, dynamic>>('/api/v1/company/team')).data!);

  @override
  Future<Team> updateWebsite(String website) async =>
      Team.fromJson((await _dio.patch<Map<String, dynamic>>('/api/v1/company', data: {'website': website})).data!);

  @override
  Future<Member> decide(String userId, MemberDecision decision) async => Member.fromJson(
    (await _dio.post<Map<String, dynamic>>('/api/v1/company/team/$userId', data: {'decision': decision})).data!,
  );

  @override
  Future<DriveStatus> driveStatus() => _drive(() => _dio.get('/api/v1/company/google-drive'));

  @override
  Future<String> driveConnectUrl() async =>
      (await _dio.post<Map<String, dynamic>>('/api/v1/company/google-drive/connect')).data!['url'] as String;

  @override
  Future<DriveStatus> driveDisconnect() => _drive(() => _dio.post('/api/v1/company/google-drive/disconnect'));

  @override
  Future<DriveStatus> driveCopyEarlier() => _drive(() => _dio.post('/api/v1/company/google-drive/copy-earlier'));

  Future<Membership> _membership(Future<Response<dynamic>> Function() call) async =>
      Membership.fromJson((await call()).data as Map<String, dynamic>);

  Future<DriveStatus> _drive(Future<Response<dynamic>> Function() call) async =>
      DriveStatus.fromJson((await call()).data as Map<String, dynamic>);
}

final companyApiProvider = Provider<CompanyApi>((ref) => DioCompanyApi(ref.watch(dioProvider)));

final teamProvider = FutureProvider.autoDispose<Team>((ref) => ref.watch(companyApiProvider).team());

final driveStatusProvider = FutureProvider.autoDispose<DriveStatus>(
  (ref) => ref.watch(companyApiProvider).driveStatus(),
);

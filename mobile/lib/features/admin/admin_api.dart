import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';

class Company {
  const Company({
    required this.id,
    required this.name,
    required this.slug,
    required this.active,
    required this.recruiterCount,
    this.approval = 'APPROVED',
    this.website,
  });

  final String id;
  final String name;
  final String slug;
  final bool active;
  final int recruiterCount;

  /// PENDING while a self-registered company waits for review (D-72).
  final String approval;
  final String? website;

  bool get pending => approval == 'PENDING';

  factory Company.fromJson(Map<String, dynamic> j) => Company(
    id: j['id'] as String,
    name: j['name'] as String,
    slug: j['slug'] as String,
    active: j['active'] as bool,
    recruiterCount: (j['recruiterCount'] as num).toInt(),
    approval: (j['approval'] as String?) ?? 'APPROVED',
    website: j['website'] as String?,
  );
}

class Recruiter {
  const Recruiter({
    required this.id,
    required this.email,
    required this.displayName,
    required this.companyId,
    required this.companyName,
    required this.active,
    required this.mustChangePassword,
    this.lastLoginAt,
  });

  final String id;
  final String email;
  final String displayName;
  final String companyId;
  final String companyName;
  final bool active;
  final bool mustChangePassword;
  final DateTime? lastLoginAt;

  factory Recruiter.fromJson(Map<String, dynamic> j) => Recruiter(
    id: j['id'] as String,
    email: j['email'] as String,
    displayName: j['displayName'] as String,
    companyId: j['companyId'] as String,
    companyName: j['companyName'] as String,
    active: j['status'] == 'ACTIVE',
    mustChangePassword: j['mustChangePassword'] as bool,
    lastLoginAt: j['lastLoginAt'] == null ? null : DateTime.parse(j['lastLoginAt'] as String),
  );
}

/// A new or reset recruiter account. [temporaryPassword] is shown once and never again.
class IssuedPassword {
  const IssuedPassword(this.recruiter, this.temporaryPassword);

  final Recruiter recruiter;
  final String temporaryPassword;

  factory IssuedPassword.fromJson(Map<String, dynamic> j) =>
      IssuedPassword(Recruiter.fromJson(j['recruiter'] as Map<String, dynamic>), j['temporaryPassword'] as String);
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.at,
    required this.action,
    required this.entityType,
    required this.entityId,
    this.actorRole,
    this.after,
  });

  final int id;
  final DateTime at;
  final String action;
  final String entityType;
  final String entityId;
  final String? actorRole;
  final Map<String, dynamic>? after;

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
    id: (j['id'] as num).toInt(),
    at: DateTime.parse(j['at'] as String),
    action: j['action'] as String,
    entityType: j['entityType'] as String,
    entityId: j['entityId'] as String,
    actorRole: j['actorRole'] as String?,
    after: j['after'] as Map<String, dynamic>?,
  );
}

class AuditPage {
  const AuditPage(this.items, this.nextBefore);

  final List<AuditEntry> items;
  final int? nextBefore;
}

/// Where CV files live (D-82). [waiting] counts files still in the database.
class CvStorageStatus {
  const CvStorageStatus({
    required this.available,
    required this.connected,
    this.account,
    this.folderUrl,
    this.inDrive = 0,
    this.waiting = 0,
    this.lastError,
    this.databaseBytes = 0,
  });

  final bool available;
  final bool connected;
  final String? account;
  final String? folderUrl;
  final int inDrive;
  final int waiting;
  final String? lastError;
  final int databaseBytes;

  factory CvStorageStatus.fromJson(Map<String, dynamic> j) => CvStorageStatus(
    available: j['available'] as bool,
    connected: j['connected'] as bool,
    account: j['account'] as String?,
    folderUrl: j['folderUrl'] as String?,
    inDrive: (j['inDrive'] as num).toInt(),
    waiting: (j['waiting'] as num).toInt(),
    lastError: j['lastError'] as String?,
    databaseBytes: (j['databaseBytes'] as num).toInt(),
  );
}

/// /api/v1/admin (docs/api.md#admin).
abstract class AdminApi {
  Future<List<Company>> companies();
  Future<Company> createCompany(String name);
  Future<Company> setCompanyActive(String id, bool active);

  /// Returns the updated company list.
  Future<List<Company>> decideCompany(String id, {required bool approve});
  Future<List<Recruiter>> recruiters({String? companyId});
  Future<IssuedPassword> createRecruiter({
    required String companyId,
    required String displayName,
    required String email,
  });
  Future<Recruiter> setRecruiterActive(String id, bool active);
  Future<IssuedPassword> resetPassword(String id);
  Future<AuditPage> audit({int? before, int limit = 50});
  Future<CvStorageStatus> cvStorage();

  /// Google's consent page for the CV storage account.
  Future<String> cvStorageConnectUrl();
}

class DioAdminApi implements AdminApi {
  DioAdminApi(this._dio);

  final Dio _dio;
  static const _base = '/api/v1/admin';

  @override
  Future<List<Company>> companies() async {
    final res = await _dio.get<List<dynamic>>('$_base/companies');
    return res.data!.map((e) => Company.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<Company> createCompany(String name) async {
    final res = await _dio.post<Map<String, dynamic>>('$_base/companies', data: {'name': name});
    return Company.fromJson(res.data!);
  }

  @override
  Future<List<Company>> decideCompany(String id, {required bool approve}) async {
    final res = await _dio.post<List<dynamic>>('$_base/companies/$id/${approve ? 'approve' : 'reject'}');
    return res.data!.map((e) => Company.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<Company> setCompanyActive(String id, bool active) async {
    final res = await _dio.patch<Map<String, dynamic>>('$_base/companies/$id', data: {'active': active});
    return Company.fromJson(res.data!);
  }

  @override
  Future<List<Recruiter>> recruiters({String? companyId}) async {
    final res = await _dio.get<List<dynamic>>('$_base/recruiters', queryParameters: {'companyId': ?companyId});
    return res.data!.map((e) => Recruiter.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<IssuedPassword> createRecruiter({
    required String companyId,
    required String displayName,
    required String email,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '$_base/recruiters',
      data: {'companyId': companyId, 'displayName': displayName, 'email': email},
    );
    return IssuedPassword.fromJson(res.data!);
  }

  @override
  Future<Recruiter> setRecruiterActive(String id, bool active) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '$_base/recruiters/$id',
      data: {'status': active ? 'ACTIVE' : 'DISABLED'},
    );
    return Recruiter.fromJson(res.data!);
  }

  @override
  Future<IssuedPassword> resetPassword(String id) async {
    final res = await _dio.post<Map<String, dynamic>>('$_base/recruiters/$id/reset-password');
    return IssuedPassword.fromJson(res.data!);
  }

  @override
  Future<CvStorageStatus> cvStorage() async {
    final res = await _dio.get<Map<String, dynamic>>('$_base/cv-storage');
    return CvStorageStatus.fromJson(res.data!);
  }

  @override
  Future<String> cvStorageConnectUrl() async {
    final res = await _dio.post<Map<String, dynamic>>('$_base/cv-storage/connect');
    return res.data!['url'] as String;
  }

  @override
  Future<AuditPage> audit({int? before, int limit = 50}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '$_base/audit',
      queryParameters: {'limit': limit, 'before': ?before},
    );
    final d = res.data!;
    return AuditPage(
      (d['items'] as List).map((e) => AuditEntry.fromJson(e as Map<String, dynamic>)).toList(),
      (d['nextBefore'] as num?)?.toInt(),
    );
  }
}

final cvStorageProvider = FutureProvider.autoDispose<CvStorageStatus>((ref) => ref.watch(adminApiProvider).cvStorage());

final adminApiProvider = Provider<AdminApi>((ref) => DioAdminApi(ref.watch(dioProvider)));

final companiesProvider = FutureProvider.autoDispose<List<Company>>((ref) => ref.watch(adminApiProvider).companies());

/// null = all companies.
final recruitersProvider = FutureProvider.autoDispose.family<List<Recruiter>, String?>(
  (ref, companyId) => ref.watch(adminApiProvider).recruiters(companyId: companyId),
);

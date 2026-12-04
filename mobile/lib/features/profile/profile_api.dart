import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';

/// One entry of a code list. [group] is a degree's level or a city's state.
class CodeOption {
  const CodeOption(this.code, this.name, [this.group]);

  final String code;
  final String name;
  final String? group;

  static const otherCode = 'OTHER';
  bool get isOther => code == otherCode;

  factory CodeOption.fromJson(Map<String, dynamic> j) =>
      CodeOption(j['code'] as String, j['name'] as String, j['group'] as String?);
}

class ProfileOptions {
  const ProfileOptions({
    required this.degrees,
    required this.branches,
    required this.cities,
    required this.minBatchYear,
    required this.maxBatchYear,
  });

  final List<CodeOption> degrees;
  final List<CodeOption> branches;
  final List<CodeOption> cities;
  final int minBatchYear;
  final int maxBatchYear;

  factory ProfileOptions.fromJson(Map<String, dynamic> j) {
    List<CodeOption> list(String key) =>
        (j[key] as List).map((e) => CodeOption.fromJson(e as Map<String, dynamic>)).toList();
    final years = j['batchYears'] as Map<String, dynamic>;
    return ProfileOptions(
      degrees: list('degrees'),
      branches: list('branches'),
      cities: list('cities'),
      minBatchYear: (years['min'] as num).toInt(),
      maxBatchYear: (years['max'] as num).toInt(),
    );
  }
}

/// What the seeker enters. Also the shape the server returns (plus display names).
class SeekerProfile {
  const SeekerProfile({
    required this.fullName,
    required this.degreeCode,
    required this.branchCode,
    required this.batchYear,
    required this.aggregatePct,
    required this.cityCode,
    this.degreeOther,
    this.branchOther,
    this.cityOther,
    this.experienceMonths = 0,
    this.experienceSummary,
    this.degreeName,
    this.branchName,
    this.cityName,
  });

  final String fullName;
  final String degreeCode;
  final String? degreeOther;
  final String branchCode;
  final String? branchOther;
  final int batchYear;
  final double aggregatePct;
  final String cityCode;
  final String? cityOther;
  final int experienceMonths;
  final String? experienceSummary;

  /// Filled in by the server.
  final String? degreeName;
  final String? branchName;
  final String? cityName;

  /// "Other" shows what the seeker typed instead of the word "Other".
  String get degreeLabel => degreeOther ?? degreeName ?? degreeCode;
  String get branchLabel => branchOther ?? branchName ?? branchCode;
  String get cityLabel => cityOther ?? cityName ?? cityCode;

  factory SeekerProfile.fromJson(Map<String, dynamic> j) => SeekerProfile(
    fullName: j['fullName'] as String,
    degreeCode: j['degreeCode'] as String,
    degreeName: j['degreeName'] as String?,
    degreeOther: j['degreeOther'] as String?,
    branchCode: j['branchCode'] as String,
    branchName: j['branchName'] as String?,
    branchOther: j['branchOther'] as String?,
    batchYear: (j['batchYear'] as num).toInt(),
    aggregatePct: (j['aggregatePct'] as num).toDouble(),
    cityCode: j['cityCode'] as String,
    cityName: j['cityName'] as String?,
    cityOther: j['cityOther'] as String?,
    experienceMonths: (j['experienceMonths'] as num?)?.toInt() ?? 0,
    experienceSummary: j['experienceSummary'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'degreeCode': degreeCode,
    'degreeOther': degreeOther,
    'branchCode': branchCode,
    'branchOther': branchOther,
    'batchYear': batchYear,
    'aggregatePct': aggregatePct,
    'cityCode': cityCode,
    'cityOther': cityOther,
    'experienceMonths': experienceMonths,
    'experienceSummary': experienceSummary,
  };
}

/// /api/v1/seeker and /api/v1/reference (docs/api.md#seeker-profile).
abstract class ProfileApi {
  Future<ProfileOptions> options();

  /// Null when the seeker hasn't saved a profile yet.
  Future<SeekerProfile?> profile();
  Future<SeekerProfile> save(SeekerProfile profile);
  Future<void> deleteAccount();
}

class DioProfileApi implements ProfileApi {
  DioProfileApi(this._dio);

  final Dio _dio;

  @override
  Future<ProfileOptions> options() async {
    final res = await _dio.get<Map<String, dynamic>>('/api/v1/reference/profile-options');
    return ProfileOptions.fromJson(res.data!);
  }

  @override
  Future<SeekerProfile?> profile() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/api/v1/seeker/profile');
      return SeekerProfile.fromJson(res.data!);
    } on DioException catch (e) {
      if (apiErrorCode(e) == 'PROFILE_NOT_FOUND') return null;
      rethrow;
    }
  }

  @override
  Future<SeekerProfile> save(SeekerProfile profile) async {
    final res = await _dio.put<Map<String, dynamic>>('/api/v1/seeker/profile', data: profile.toJson());
    return SeekerProfile.fromJson(res.data!);
  }

  @override
  Future<void> deleteAccount() => _dio.delete<void>('/api/v1/seeker/account');
}

final profileApiProvider = Provider<ProfileApi>((ref) => DioProfileApi(ref.watch(dioProvider)));

final profileOptionsProvider = FutureProvider<ProfileOptions>((ref) => ref.watch(profileApiProvider).options());

final myProfileProvider = FutureProvider.autoDispose<SeekerProfile?>((ref) => ref.watch(profileApiProvider).profile());

/// 72.0 -> "72", 72.5 -> "72.5".
String formatPercent(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// 0 -> "Fresher", 18 -> "1 year 6 months experience".
String describeExperience(int months) {
  if (months == 0) return 'Fresher';
  final y = months ~/ 12, m = months % 12;
  final parts = [if (y > 0) '$y ${y == 1 ? 'year' : 'years'}', if (m > 0) '$m ${m == 1 ? 'month' : 'months'}'];
  return '${parts.join(' ')} experience';
}

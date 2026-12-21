import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/features/company/company_api.dart';

/// In-memory stand-in for /api/v1/company.
class FakeCompanyApi implements CompanyApi {
  final List<DirectoryEntry> companies = [
    const DirectoryEntry(id: 'c1', name: 'BhaskyITSolutions', website: 'https://mybitsolutions.com'),
    const DirectoryEntry(id: 'c2', name: 'Wipro'),
  ];
  final List<String> joined = [];
  final List<String> registered = [];
  final List<(String, String)> decisions = [];
  List<Member> members = [
    const Member(userId: 'u-recruiter', name: 'Priya Sharma', status: 'ACTIVE', companyAdmin: true),
    const Member(userId: 'u-tanuja', name: 'Tanuja', email: 'tanuja@company.test', status: 'PENDING'),
  ];
  DriveStatus drive = const DriveStatus(available: true, connected: false);
  int connects = 0;

  @override
  Future<List<DirectoryEntry>> directory(String query) async =>
      companies.where((c) => c.name.toLowerCase().contains(query.toLowerCase())).toList();

  @override
  Future<Membership> register({required String name, String? website, String? jobTitle}) async {
    registered.add(name);
    return Membership(status: 'ACTIVE', companyName: name, companyApproval: 'PENDING', companyAdmin: true);
  }

  @override
  Future<Membership> join(String companyId, {String? jobTitle}) async {
    joined.add(companyId);
    return Membership(
      status: 'PENDING',
      companyId: companyId,
      companyName: 'BhaskyITSolutions',
      companyApproval: 'APPROVED',
    );
  }

  @override
  Future<Membership> cancelRequest() async => Membership.none;

  @override
  Future<Team> team() async => Team(companyName: 'Wipro', members: members);

  @override
  Future<Team> updateWebsite(String website) => team();

  @override
  Future<Member> decide(String userId, MemberDecision decision) async {
    decisions.add((userId, decision));
    final m = members.firstWhere((x) => x.userId == userId);
    final next = Member(
      userId: m.userId,
      name: m.name,
      email: m.email,
      status: decision == 'APPROVE' ? 'ACTIVE' : 'REJECTED',
    );
    members = [
      for (final x in members)
        if (x.userId != userId) x else if (decision == 'APPROVE') next,
    ];
    return next;
  }

  @override
  Future<DriveStatus> driveStatus() async => drive;

  @override
  Future<String> driveConnectUrl() async {
    connects++;
    return 'https://accounts.google.test/consent';
  }

  @override
  Future<DriveStatus> driveDisconnect() async => drive = const DriveStatus(available: true, connected: false);

  @override
  Future<DriveStatus> driveCopyEarlier() async => drive;
}

Override companyApiOverride([FakeCompanyApi? api]) => companyApiProvider.overrideWithValue(api ?? FakeCompanyApi());

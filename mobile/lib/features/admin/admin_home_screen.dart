import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/motion.dart';
import '../share/share_site.dart';
import 'audit_tab.dart';
import 'companies_tab.dart';
import 'recruiters_tab.dart';
import 'storage_tab.dart';

/// Admin area: companies, recruiter accounts, audit log, CV storage. Bottom navigation on phones,
/// a side rail on wide (web) screens.
class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({super.key, this.storageResult});

  /// Set when Google sends the admin back after connecting CV storage; opens that tab.
  final String? storageResult;

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  late int _tab = widget.storageResult == null ? 0 : 3;

  static const _titles = ['Companies', 'Recruiters', 'Audit log', 'Storage'];
  static const _icons = [Icons.business, Icons.badge, Icons.history, Icons.cloud_outlined];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final body = IndexedStack(
      index: _tab,
      children: [
        const CompaniesTab(),
        const RecruitersTab(),
        const AuditTab(),
        StorageTab(result: widget.storageResult),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          if (ref.watch(authControllerProvider) case SignedIn(:final user) when user.canRecruit)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: () => context.go('/recruiter'),
              icon: const Icon(Icons.event_note_rounded),
              label: Text(user.companyName == null ? 'My drives' : '${user.companyName} drives'),
            ),
          IconButton(
            tooltip: 'Share JobDrives',
            icon: const Icon(Icons.qr_code_2_rounded),
            onPressed: () => showShareSite(context),
          ),
          PopupMenuButton<String>(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle),
            onSelected: (v) => v == 'password'
                ? context.push('/change-password')
                : ref.read(authControllerProvider.notifier).signOut(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'password', child: Text('Change password')),
              PopupMenuItem(value: 'signout', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: [
                    for (var i = 0; i < _titles.length; i++)
                      NavigationRailDestination(icon: Icon(_icons[i]), label: Text(_titles[i])),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? const CreditFooter()
          : GlassDock(
              child: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                destinations: [
                  for (var i = 0; i < _titles.length; i++)
                    NavigationDestination(icon: Icon(_icons[i]), label: _titles[i]),
                ],
              ),
            ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/widgets/brand.dart';
import '../share/share_site.dart';
import 'audit_tab.dart';
import 'companies_tab.dart';
import 'recruiters_tab.dart';

/// Admin area: companies, recruiter accounts, audit log. Bottom navigation on phones,
/// a side rail on wide (web) screens.
class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  int _tab = 0;

  static const _titles = ['Companies', 'Recruiters', 'Audit log'];
  static const _icons = [Icons.business, Icons.badge, Icons.history];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final body = IndexedStack(index: _tab, children: const [CompaniesTab(), RecruitersTab(), AuditTab()]);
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
                    for (var i = 0; i < 3; i++)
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
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                for (var i = 0; i < 3; i++) NavigationDestination(icon: Icon(_icons[i]), label: _titles[i]),
              ],
            ),
    );
  }
}

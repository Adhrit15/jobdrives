import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import 'company_api.dart';

/// For company admins (D-72, D-76): approve recruiters who ask to join, manage the team, and
/// connect the company's Google Drive for a copy of every applicant's CV.
class CompanyScreen extends ConsumerStatefulWidget {
  const CompanyScreen({super.key, this.driveResult});

  /// connected, cancelled, failed, expired or denied: where the Google consent page sent us back.
  final String? driveResult;

  @override
  ConsumerState<CompanyScreen> createState() => _CompanyScreenState();
}

class _CompanyScreenState extends ConsumerState<CompanyScreen> {
  @override
  void initState() {
    super.initState();
    final r = widget.driveResult;
    if (r != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = switch (r) {
          'connected' => 'Google Drive connected. New CVs will be copied there.',
          'cancelled' => 'Google Drive was not connected.',
          'denied' => 'Only company admins can connect Google Drive.',
          _ => "Google Drive couldn't be connected. Try again.",
        };
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is SignedIn ? auth.user : null;
    final admin = user?.isCompanyAdmin ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(user?.companyName ?? 'Company')),
      bottomNavigationBar: const CreditFooter(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(teamProvider);
                ref.invalidate(driveStatusProvider);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  const _DriveCard(),
                  const SizedBox(height: 16),
                  if (admin) const _TeamSection() else const _NotAdminNote(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotAdminNote extends StatelessWidget {
  const _NotAdminNote();

  @override
  Widget build(BuildContext context) => const Card(
    child: ListTile(
      leading: Icon(Icons.info_outline),
      title: Text('Team and approvals'),
      subtitle: Text("Your company's admins approve new recruiters and manage the team."),
    ),
  );
}

class _TeamSection extends ConsumerWidget {
  const _TeamSection();

  Future<void> _decide(BuildContext context, WidgetRef ref, Member m, String decision) async {
    if (decision == 'REMOVE') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Remove ${m.name}?'),
          content: const Text("They'll be signed out and can no longer see or run your company's drives."),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await ref.read(companyApiProvider).decide(m.userId, decision);
      ref.invalidate(teamProvider);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final me = switch (ref.watch(authControllerProvider)) {
      SignedIn(:final user) => user.id,
      _ => null,
    };
    return AsyncView<Team>(
      value: ref.watch(teamProvider),
      loadingLabel: 'Loading your team',
      onRetry: () => ref.invalidate(teamProvider),
      data: (team) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Requests to join', style: text.titleMedium),
          const SizedBox(height: 8),
          if (team.pending.isEmpty)
            const Card(
              child: ListTile(title: Text('No requests waiting'), leading: Icon(Icons.inbox_outlined)),
            )
          else
            for (final m in team.pending)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.name, style: text.titleSmall),
                      Text([m.jobTitle, m.email].whereType<String>().join(' · ')),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: () => _decide(context, ref, m, 'APPROVE'),
                            child: Text('Approve', semanticsLabel: 'Approve ${m.name}'),
                          ),
                          OutlinedButton(
                            onPressed: () => _decide(context, ref, m, 'REJECT'),
                            child: Text('Decline', semanticsLabel: 'Decline ${m.name}'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 20),
          Text('Team (${team.active.length})', style: text.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (final m in team.active)
                  ListTile(
                    leading: CircleAvatar(child: Text(m.name.isEmpty ? '?' : m.name[0].toUpperCase())),
                    title: Text(m.name),
                    subtitle: Text([if (m.companyAdmin) 'Admin', m.jobTitle, m.email].whereType<String>().join(' · ')),
                    trailing: m.userId == me
                        ? const Text('You')
                        : PopupMenuButton<String>(
                            tooltip: 'Options for ${m.name}',
                            onSelected: (d) => _decide(context, ref, m, d),
                            itemBuilder: (_) => [
                              if (m.companyAdmin)
                                const PopupMenuItem(value: 'REVOKE_ADMIN', child: Text('Remove admin rights'))
                              else
                                const PopupMenuItem(value: 'MAKE_ADMIN', child: Text('Make admin')),
                              const PopupMenuItem(value: 'REMOVE', child: Text('Remove from company')),
                            ],
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DriveCard extends ConsumerStatefulWidget {
  const _DriveCard();

  @override
  ConsumerState<_DriveCard> createState() => _DriveCardState();
}

class _DriveCardState extends ConsumerState<_DriveCard> {
  bool _busy = false;

  Future<void> _act(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final auth = ref.watch(authControllerProvider);
    final admin = auth is SignedIn && auth.user.isCompanyAdmin;
    final api = ref.read(companyApiProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AsyncView<DriveStatus>(
          value: ref.watch(driveStatusProvider),
          loadingLabel: 'Checking Google Drive',
          onRetry: () => ref.invalidate(driveStatusProvider),
          data: (s) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.add_to_drive_rounded),
                  const SizedBox(width: 10),
                  Expanded(child: Text('CV copies in Google Drive', style: text.titleMedium)),
                ],
              ),
              const SizedBox(height: 8),
              if (!s.available)
                const Text(
                  "Not set up on this site yet. When it is, a company admin connects the company's Google account "
                  'and every applicant\'s CV is copied into a "JobDrives CVs" folder there.',
                )
              else if (!s.connected) ...[
                const Text(
                  'Connect your company\'s Google account. JobDrives creates a "JobDrives CVs" folder there and puts '
                  'a copy of every CV candidates share with you when they apply, named by candidate, role and '
                  'drive, so you can search them in Drive later. JobDrives can only see the files it creates.',
                ),
                const SizedBox(height: 12),
                if (admin)
                  FilledButton.icon(
                    icon: const Icon(Icons.link),
                    label: const Text('Connect Google Drive'),
                    onPressed: _busy
                        ? null
                        : () => _act(() async {
                            final url = await api.driveConnectUrl();
                            await launchUrl(Uri.parse(url), webOnlyWindowName: '_self');
                          }),
                  )
                else
                  const Text('Ask a company admin to connect it.'),
              ] else ...[
                Text('Connected${s.account == null ? '' : ' as ${s.account}'}.'),
                const SizedBox(height: 4),
                Text('${s.copied} copied · ${s.waiting} waiting · ${s.failed} failed'),
                if (s.lastError != null && s.failed > 0) ...[
                  const SizedBox(height: 4),
                  Text('Last problem: ${s.lastError}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (s.folderUrl != null)
                      FilledButton.icon(
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Open folder'),
                        onPressed: () => launchUrl(Uri.parse(s.folderUrl!), webOnlyWindowName: '_blank'),
                      ),
                    if (admin) ...[
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _act(() async {
                                await api.driveCopyEarlier();
                                ref.invalidate(driveStatusProvider);
                              }),
                        child: const Text('Copy earlier CVs too'),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _act(() async {
                                await api.driveDisconnect();
                                ref.invalidate(driveStatusProvider);
                              }),
                        child: const Text('Disconnect'),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.manage_search),
                label: const Text('Search all CVs in the CV bank'),
                onPressed: () => context.push('/recruiter/cv-bank'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

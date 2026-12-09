import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/auth_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';
import '../auth/session_controller.dart';
import 'auth_form_state.dart';

/// Active sessions (`GET /me/sessions`) with revoke
/// (`DELETE /me/sessions/{id}`). This device's token is marked; revoking it
/// signs out here.
///
/// Note: the server keeps one buyer token at a time (every login deletes the
/// previous one), so the list is usually just this device.
// BACKEND: AVAILABLE GET /me/sessions, DELETE /me/sessions/{tokenId}
// BACKEND: MISSING device names (device_label is always null) and an
// is_current flag (the app reads its token id from the «id|…» token)
class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen>
    with AuthFormState {
  List<BuyerSessionInfo>? _sessions;
  bool _loading = true;
  int? _revoking;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      clearErrors();
    });
    try {
      final rows = await ref.read(sessionProvider.notifier).sessions();
      if (mounted) setState(() => _sessions = rows);
    } catch (error) {
      handleAuthError(error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _revoke(BuyerSessionInfo row, {required bool current}) async {
    if (_revoking != null || coolingDown) return;
    final ok = await confirmAction(
      context,
      title: current ? AuthStrings.revokeCurrentTitle : AuthStrings.revokeTitle,
      body: current ? AuthStrings.revokeCurrentBody : null,
      confirmLabel: AuthStrings.revoke,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final router = GoRouter.of(context);
    setState(() {
      clearErrors();
      _revoking = row.id;
    });
    try {
      await ref.read(sessionProvider.notifier).revokeSession(row.id);
      if (current) {
        router.go('/account');
        return;
      }
      if (!mounted) return;
      setState(
        () => _sessions = [
          for (final item in _sessions ?? const <BuyerSessionInfo>[])
            if (item.id != row.id) item,
        ],
      );
      showToast(context, AuthStrings.revoked);
    } catch (error) {
      handleAuthError(error);
    } finally {
      if (mounted) setState(() => _revoking = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentId = ref.read(sessionProvider.notifier).currentTokenId;
    final rows = _sessions;
    return Scaffold(
      appBar: AppBar(title: const Text(ShopStrings.sessions)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsetsDirectional.only(bottom: 24),
          children: [
            if (_loading && rows == null)
              const Padding(
                padding: EdgeInsetsDirectional.all(16),
                child: Column(
                  children: [
                    SkeletonBox(height: 72),
                    SizedBox(height: 12),
                    SkeletonBox(height: 72),
                  ],
                ),
              )
            else if (rows == null)
              StatusMessage(
                title: formError ?? AuthStrings.failed,
                actionLabel: AuthStrings.retry,
                onAction: _load,
              )
            else if (rows.isEmpty)
              const EmptyState(
                icon: Icons.devices_outlined,
                title: AuthStrings.noSessions,
              )
            else
              SectionCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final row in rows)
                      _SessionTile(
                        row: row,
                        // Without a token id, a single row is this device.
                        current: currentId == null
                            ? rows.length == 1
                            : row.id == currentId,
                        busy: _revoking == row.id,
                        onRevoke: (current) => _revoke(row, current: current),
                      ),
                  ],
                ),
              ),
            if (rows != null && formError != null)
              Padding(
                padding: const EdgeInsetsDirectional.all(16),
                child: Text(
                  formError!,
                  key: const ValueKey('sessions-error'),
                  style: DooryTypography.label(context)
                      .copyWith(color: DooryColors.danger),
                ),
              ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
              child: Text(
                AuthStrings.oneSessionNote,
                style: DooryTypography.cardMeta(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.row,
    required this.current,
    required this.busy,
    required this.onRevoke,
  });

  final BuyerSessionInfo row;
  final bool current;
  final bool busy;
  final ValueChanged<bool> onRevoke;

  @override
  Widget build(BuildContext context) {
    final used = row.lastUsedAt ?? row.createdAt;
    return Padding(
      key: ValueKey('session-${row.id}'),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
      child: Row(
        children: [
          const Icon(
            Icons.smartphone_outlined,
            color: DooryColors.primaryStrong,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.deviceLabel ?? AuthStrings.unknownDevice,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.body(context),
                ),
                if (current) ...[
                  const SizedBox(height: 4),
                  const StatusPill(
                    key: ValueKey('session-current'),
                    label: AuthStrings.thisDevice,
                    tone: PillTone.success,
                  ),
                ],
                if (used != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    AuthStrings.lastUsed(used),
                    style: DooryTypography.cardMeta(context),
                  ),
                ],
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsetsDirectional.all(12),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            TextButton(
              key: ValueKey('session-revoke-${row.id}'),
              onPressed: () => onRevoke(current),
              style: TextButton.styleFrom(foregroundColor: DooryColors.danger),
              child: Text(current ? ShopStrings.logout : AuthStrings.revoke),
            ),
        ],
      ),
    );
  }
}

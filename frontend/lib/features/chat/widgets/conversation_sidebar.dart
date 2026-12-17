import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_provider.dart';
import '../../../providers/chat_provider.dart';
import '../../profile/profile_screen.dart';
import '../../settings/settings_screen.dart';

class ConversationSidebar extends ConsumerWidget {
  const ConversationSidebar({super.key});

  void _closeDrawer(BuildContext context) {
    final scaffold = Scaffold.of(context);
    if (scaffold.hasDrawer && scaffold.isDrawerOpen) scaffold.closeDrawer();
  }

  void _select(BuildContext context, VoidCallback action) {
    action();
    _closeDrawer(context);
  }

  Future<void> _push(BuildContext context, Widget screen) async {
    final scaffold = Scaffold.of(context);
    if (scaffold.hasDrawer && scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _renameDialog(BuildContext context, WidgetRef ref, int id, String current) async {
    final controller = TextEditingController(text: current);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename conversation'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (title != null && title.isNotEmpty) {
      await ref.read(chatProvider.notifier).renameConversation(id, title);
    }
  }

  Future<void> _deleteDialog(BuildContext context, WidgetRef ref, int id, String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: Text('“$title” and all its messages will be permanently deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(chatProvider.notifier).deleteConversation(id);
    }
  }

  Widget _ghostRow(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 20, color: scheme.onSurface),
            const SizedBox(width: 12),
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final chat = ref.watch(chatProvider);
    final user = ref.watch(authProvider.select((s) => s.user));
    final initials = (user?.displayName.isNotEmpty == true ? user!.displayName[0].toUpperCase() : '?');

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _ghostRow(
              context,
              Icons.edit_outlined,
              'New chat',
              () => _select(context, () => ref.read(chatProvider.notifier).newChat()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search chats',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
              ),
              onChanged: (v) => ref.read(chatProvider.notifier).setSearchQuery(v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Text('Chats',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          Expanded(
            child: chat.loadingConversations
                ? const Center(child: CircularProgressIndicator())
                : chat.filteredConversations.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text('No conversations yet',
                            style: TextStyle(color: scheme.onSurfaceVariant)))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemCount: chat.filteredConversations.length + (chat.hasMoreConversations ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (i >= chat.filteredConversations.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Center(
                                child: chat.loadingMoreConversations
                                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                    : TextButton(
                                        onPressed: () => ref.read(chatProvider.notifier).loadMoreConversations(),
                                        child: const Text('Reload more'),
                                      ),
                              ),
                            );
                          }
                          final conv = chat.filteredConversations[i];
                          final active = conv.id == chat.activeConversationId;
                          return ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            selected: active,
                            selectedTileColor: scheme.surfaceContainerHighest,
                            title: Text(conv.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: scheme.onSurface,
                                  fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                                )),
                            trailing: PopupMenuButton<String>(
                              color: scheme.surfaceContainerHighest,
                              icon: Icon(Icons.more_horiz, size: 20, color: scheme.onSurfaceVariant),
                              onSelected: (value) {
                                if (value == 'rename') {
                                  _renameDialog(context, ref, conv.id, conv.title);
                                } else if (value == 'delete') {
                                  _deleteDialog(context, ref, conv.id, conv.title);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'rename', child: Text('Rename')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                            onTap: () => _select(
                              context,
                              () => ref.read(chatProvider.notifier).openConversation(conv.id),
                            ),
                          );
                        },
                      ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: _ghostRow(
              context,
              Icons.settings_outlined,
              'Settings',
              () => _push(context, const SettingsScreen()),
            ),
          ),
          InkWell(
            onTap: () => _push(context, const ProfileScreen()),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: scheme.surfaceContainerHighest,
                    child: Text(initials,
                        style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user?.displayName ?? 'Profile',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium),
                        Text(user?.email ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Logout',
                    icon: Icon(Icons.logout, size: 20, color: scheme.onSurfaceVariant),
                    onPressed: () => ref.read(authProvider.notifier).logout(),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

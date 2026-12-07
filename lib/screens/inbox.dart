import 'package:flutter/material.dart';

import '../api.dart';
import '../push.dart';
import '../strings.dart';
import '../widgets.dart';
import 'announcements.dart';
import 'complaints.dart';
import 'contacts.dart';
import 'management.dart';
import 'tickets.dart';
import 'web_page.dart';

IconData categoryIcon(String? category) {
  switch (category) {
    case 'it_tickets':
      return Icons.confirmation_number_outlined;
    case 'ticket_updates':
      return Icons.reply;
    case 'complaints':
      return Icons.campaign_outlined;
    case 'contacts':
      return Icons.mail_outline;
    case 'careers':
      return Icons.work_outline;
    case 'announcements':
      return Icons.campaign;
    case 'accounts':
      return Icons.person_add_alt_1_outlined;
    case 'units':
      return Icons.apartment_outlined;
    case 'profile':
      return Icons.badge_outlined;
    case 'reports':
      return Icons.insert_chart_outlined;
    default:
      return Icons.notifications_none;
  }
}

/// Opens the screen a notification points at. Returns false when there is none
/// (or the user is not allowed to manage that area).
///
/// Kinds without a screen of their own (unit membership, profile reminders and approval,
/// the admins' weekly report, and any kind added on the server later) carry a website
/// page: it opens signed in. The server only signs the web view in for pages this user may open.
Future<bool> openTarget(BuildContext context, PushTarget target) async {
  final id = target.entityId;

  Widget? screen;
  if (id != null) {
    switch (target.category) {
      case 'it_tickets':
        if (api.can('it_tickets')) screen = TicketDetailScreen(id: id, admin: true);
        break;
      case 'ticket_updates':
        screen = TicketDetailScreen(id: id, admin: false);
        break;
      case 'complaints':
        if (api.can('complaints')) screen = ComplaintDetailScreen(id: id);
        break;
      case 'contacts':
        if (api.can('contacts')) screen = ContactDetailScreen(id: id);
        break;
      case 'announcements':
        screen = AnnouncementDetailScreen(id: id);
        break;
      case 'accounts':
        if (api.can('users')) screen = const PendingUsersScreen();
        break;
      case 'careers':
        if (api.can('careers')) screen = ApplicationDetailScreen(id: id);
        break;
    }
  }

  final path = target.webPath;
  if (screen == null && path != null) {
    screen = WebPageScreen(path: path, title: webPageTitle(context, target.category));
  }

  if (screen == null) return false;
  final destination = screen;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => destination));
  return true;
}

/// The title bar of a website page opened from a notification.
String webPageTitle(BuildContext context, String category) {
  final s = S.of(context);
  switch (category) {
    case 'units':
      return s.t('notif_units');
    case 'profile':
      return s.t('notif_profile');
    case 'reports':
      return s.t('notif_reports');
    default:
      return s.t('inbox');
  }
}

/// One notification row; marks it read and opens what it points at. Shared by the inbox and the home screen.
class NotificationCard extends StatelessWidget {
  const NotificationCard({super.key, required this.item, required this.onChanged});

  final Map<String, dynamic> item;
  final VoidCallback onChanged;

  Future<void> _open(BuildContext context) async {
    if (item['read_at'] == null) {
      try {
        await api.post('/notifications/${item['id']}/read');
      } catch (_) {
        // Opening the item matters more than the read flag
      }
    }
    if (!context.mounted) return;

    final opened = await openTarget(
      context,
      PushTarget(item['category']?.toString() ?? '', item['entity_id'] as int?, webPath: item['web_path'] as String?),
    );

    if (!opened && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(item['title']?.toString() ?? ''),
          content: SelectableText(item['body']?.toString() ?? ''),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(S.of(context).t('close'))),
          ],
        ),
      );
    }

    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final unread = item['read_at'] == null;
    return ItemCard(
      icon: categoryIcon(item['category']?.toString()),
      title: item['title']?.toString() ?? '',
      subtitle: item['body']?.toString(),
      trailing: relativeDate(context, item['created_at']),
      unread: unread,
      onTap: () => _open(context),
    );
  }
}

class InboxTab extends StatefulWidget {
  const InboxTab({super.key, required this.onChanged});

  /// Lets the home screen refresh its unread badge.
  final VoidCallback onChanged;

  @override
  State<InboxTab> createState() => InboxTabState();
}

class InboxTabState extends State<InboxTab> {
  final _list = GlobalKey<PagedListState>();
  String _filter = 'all';
  String _search = '';

  void refresh() => _list.currentState?.refresh();

  Future<void> _markAll() async {
    try {
      await api.post('/notifications/read-all');
      refresh();
      widget.onChanged();
    } catch (e) {
      if (mounted) toast(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: FilterBar(
                segments: {'all': s.t('all'), 'unread': s.t('unread')},
                selected: _filter,
                onChanged: (value) => setState(() => _filter = value),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10, top: 6),
              child: IconButton.filledTonal(
                tooltip: s.t('mark_all'),
                onPressed: _markAll,
                icon: const Icon(Icons.done_all),
              ),
            ),
          ],
        ),
        SearchField(onChanged: (value) => setState(() => _search = value)),
        Expanded(
          child: PagedList(
            key: _list,
            path: '/notifications',
            query: {if (_filter == 'unread') 'unread': '1', if (_search.isNotEmpty) 'search': _search},
            emptyIcon: Icons.notifications_none,
            itemBuilder: (context, item, refreshList) => NotificationCard(
              item: item,
              onChanged: () {
                refreshList();
                widget.onChanged();
              },
            ),
          ),
        ),
      ],
    );
  }
}

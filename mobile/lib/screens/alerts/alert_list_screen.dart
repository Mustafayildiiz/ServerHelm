import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/alert_providers.dart';
import '../../providers/app_providers.dart';
import '../../providers/notification_providers.dart';
import '../../providers/paged_list.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../root_top_bar.dart';
import 'alert_parts.dart';

/// Asks for the section "Bildirimler". The screen stays alive behind the other
/// destinations, so every request has to be a new object: asking twice works too.
class NotificationsRequest {}

enum _Section { alerts, notifications }

/// 11. Alerts of all servers, and the notifications of the user.
class AlertListScreen extends ConsumerStatefulWidget {
  const AlertListScreen({super.key, this.request});

  final NotificationsRequest? request;

  @override
  ConsumerState<AlertListScreen> createState() => _AlertListScreenState();
}

class _AlertListScreenState extends ConsumerState<AlertListScreen> {
  late _Section _section = widget.request == null
      ? _Section.alerts
      : _Section.notifications;
  AlertStatus _status = AlertStatus.open;

  /// The sections are different lists. This keeps the pill of the segment sliding from
  /// one to the other.
  final _segmentKey = GlobalKey();

  AlertList get _alerts => ref.read(alertsProvider(_status).notifier);
  NotificationList get _notifications =>
      ref.read(notificationsProvider.notifier);

  @override
  void didUpdateWidget(AlertListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final request = widget.request;
    if (request != null && request != oldWidget.request) {
      _section = _Section.notifications;
    }
  }

  Future<void> _refresh() {
    switch (_section) {
      case _Section.alerts:
        ref.invalidate(unreadCountProvider);
        return _alerts.refresh();
      case _Section.notifications:
        return _notifications.refresh();
    }
  }

  void _refreshQuietly() => _refresh().ignore();

  Future<void> _change(String alertId, AlertAction action) =>
      changeAlert(context, ref, alertId, action, reload: _refreshQuietly);

  void _openNotification(AppNotification notification) {
    final marked = _notifications.markRead(notification);
    if (notification.alertId case final alertId?) {
      // Opening the alert matters more. If this failed, the dot is back on the return.
      marked.ignore();
      context.push(AppRoutes.alert(alertId));
      return;
    }
    showChangeResult(
      context,
      marked.then((_) => true),
      reload: _refreshQuietly,
    );
  }

  Future<void> _readAll() => showChangeResult(
    context,
    ref.read(readAllProvider.notifier).submit(null),
    reload: _refreshQuietly,
  );

  // Page.

  @override
  Widget build(BuildContext context) {
    final segment = Consumer(
      key: _segmentKey,
      builder: (_, ref, _) => Segment(
        options: {
          _Section.alerts: Strings.alerts,
          _Section.notifications: Strings.notificationsWith(
            ref.watch(unreadCountProvider).value ?? 0,
          ),
        },
        selected: _section,
        onChanged: (section) => setState(() => _section = section),
      ),
    );
    return AppPage(
      topBar: rootTopBar(context, ref, title: Strings.navAlerts),
      tool: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.segmentTool),
          child: segment,
        ),
      ),
      startsWithFilters: _section == _Section.alerts,
      builder: (context, padding) => AutoRefresh(
        every: AutoRefresh.usual,
        edgeOffset: padding.top,
        onRefresh: _refresh,
        child: Consumer(
          builder: (context, ref, _) {
            final top = [if (!AppPage.hasHeaderRow(context)) segment];
            return switch (_section) {
              _Section.alerts => _alertList(context, ref, padding, top),
              _Section.notifications => _notificationList(ref, padding, top),
            };
          },
        ),
      ),
    );
  }

  Widget _alertList(
    BuildContext context,
    WidgetRef ref,
    EdgeInsets padding,
    List<Widget> top,
  ) {
    final now = ref.watch(clockProvider)();
    final managesRules = ref.watch(
      serversProvider(allServers).select(
        (servers) =>
            servers.value?.any(
              (server) => server.can(Capability.alertManage),
            ) ??
            false,
      ),
    );
    void openRules() => context.push(AppRoutes.alertRules);

    final landscape = AppPage.hasHeaderRow(context);
    final chips = _filters();
    return _PagedList(
      padding: padding,
      header: [
        ...top,
        if (landscape && managesRules)
          FilterRow(
            chips: chips,
            button: CompactButton(
              label: Strings.titleAlertRules,
              onTap: openRules,
            ),
          )
        else
          chips,
      ],
      footer: [
        if (managesRules && !landscape)
          ListGroup(
            children: [
              SettingRow(
                icon: AppIcons.funnel,
                label: Strings.titleAlertRules,
                onTap: openRules,
              ),
            ],
          ),
      ],
      value: ref.watch(alertsProvider(_status)),
      errorTitle: Strings.alertsFailed,
      onRetry: () => ref.invalidate(alertsProvider(_status)),
      onMore: () => _alerts.more(),
      empty: _noAlerts(),
      itemBuilder: (alert) => AlertTile(
        key: ValueKey(alert.id),
        alert: alert,
        now: now,
        onTap: () => context.push(AppRoutes.alert(alert.id)),
        onAction: (action) => _change(alert.id, action),
      ),
    );
  }

  FilterChipWrap _filters() => FilterChipWrap(
    children: [
      for (final (status, label) in const [
        (AlertStatus.open, Strings.filterOpen),
        (AlertStatus.acknowledged, Strings.filterAcknowledged),
        (AlertStatus.resolved, Strings.filterResolved),
      ])
        AppFilterChip(
          label: label,
          selected: _status == status,
          onTap: () => setState(() => _status = status),
        ),
    ],
  );

  Widget _noAlerts() => FeedbackState.empty(
    icon: AppIcons.checkCircle,
    title: switch (_status) {
      AlertStatus.acknowledged => Strings.noAcknowledgedAlerts,
      AlertStatus.resolved => Strings.noResolvedAlerts,
      _ => Strings.noOpenAlerts,
    },
    message: _status == AlertStatus.open ? Strings.noOpenAlertsText : null,
  );

  Widget _notificationList(
    WidgetRef ref,
    EdgeInsets padding,
    List<Widget> top,
  ) {
    final now = ref.watch(clockProvider)();
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final isMarking = ref.watch(readAllProvider).busy;
    return _PagedList(
      padding: padding,
      header: [
        ...top,
        if (unread > 0)
          HeaderLink(
            label: Strings.readAll,
            onPressed: isMarking ? null : _readAll,
          ),
      ],
      value: ref.watch(notificationsProvider),
      errorTitle: Strings.notificationsFailed,
      onRetry: () => ref.invalidate(notificationsProvider),
      onMore: () => _notifications.more(),
      empty: const FeedbackState.empty(
        icon: AppIcons.bell,
        title: Strings.noNotifications,
        message: Strings.noNotificationsText,
      ),
      itemBuilder: (notification) => Keep(
        key: ValueKey(notification.id),
        value: (
          title: notification.title,
          body: notification.body,
          time: formatElapsed(notification.createdAt, now),
          isUnread: notification.readAt == null,
          opens: notification.alertId != null,
        ),
        builder: (_, shown) => NotificationRow(
          title: shown.title,
          body: shown.body,
          time: shown.time,
          isUnread: shown.isUnread,
          onTap: shown.isUnread || shown.opens
              ? () => _openNotification(notification)
              : null,
        ),
      ),
    );
  }
}

/// One section: its controls, the loaded pages, and what follows after the last one.
class _PagedList<T> extends StatelessWidget {
  const _PagedList({
    required this.padding,
    required this.header,
    this.footer = const [],
    required this.value,
    required this.errorTitle,
    required this.onRetry,
    required this.onMore,
    required this.empty,
    required this.itemBuilder,
  });

  final EdgeInsets padding;
  final List<Widget> header;
  final List<Widget> footer;
  final AsyncValue<PagedList<T>> value;
  final String errorTitle;
  final VoidCallback onRetry;
  final VoidCallback onMore;
  final Widget empty;
  final Widget Function(T item) itemBuilder;

  Widget _page(List<Widget> content) => AppPageList(
    padding: padding,
    header: [...header, ...content],
    itemCount: 0,
    itemBuilder: (_, _) => const SizedBox.shrink(),
  );

  @override
  Widget build(BuildContext context) => DataView(
    value: value,
    errorTitle: errorTitle,
    onRetry: onRetry,
    loadingCards: 3,
    // The list covers all servers, so no answer is about losing one.
    list: null,
    frame: (state) => _page([state, ...footer]),
    builder: (context, list) {
      if (list.isEmpty) return _page([empty, ...footer]);
      final end = [
        if (list.hasMore)
          LoadMore(
            errorTitle: errorTitle,
            isLoading: list.isLoadingMore,
            error: list.moreError,
            onLoad: onMore,
          ),
        ...footer,
      ];
      final count = list.items.length;
      return AppPageList(
        padding: padding,
        header: header,
        fullWidth: true,
        itemCount: count + end.length,
        itemBuilder: (_, index) =>
            index < count ? itemBuilder(list.items[index]) : end[index - count],
      );
    },
  );
}

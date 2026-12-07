import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Unread notification bell button matching the Mobile app bar indicator.
class WebNotificationBell extends StatelessWidget {
  const WebNotificationBell({
    super.key,
    required this.onPressed,
  });

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final repo = deps.notificationRepository;
    final user = deps.authRepository.currentUser;
    final isPremium = SubscriptionScope.maybeOf(context)?.isPremium ?? false;

    if (repo == null || user == null) {
      return IconButton(
        tooltip: 'Notifications',
        icon: const Icon(Icons.notifications_none_outlined),
        onPressed: onPressed,
      );
    }

    return StreamBuilder<UserProfile?>(
      stream: deps.userRepository.watchProfile(user.uid),
      builder: (_, profileSnap) {
        final country = profileSnap.data?.country ?? '';
        return StreamBuilder<Set<String>>(
          stream: repo.watchReadIds(user.uid),
          builder: (_, readsSnap) {
            final readIds = readsSnap.data ?? const <String>{};
            return StreamBuilder<List<AppNotification>>(
              stream: repo.watchNotifications(),
              builder: (_, notifSnap) {
                final unread = (notifSnap.data ?? const <AppNotification>[])
                    .where((n) =>
                        n.matchesUser(
                          uid: user.uid,
                          email: user.email,
                          isPremium: isPremium,
                          country: country,
                        ) &&
                        !readIds.contains(n.id))
                    .length;

                return IconButton(
                  tooltip: unread == 0
                      ? 'Notifications'
                      : '$unread unread notifications',
                  onPressed: onPressed,
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.notifications_none_outlined),
                      if (unread > 0)
                        Positioned(
                          right: -6,
                          top: -6,
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: const BoxDecoration(
                              color: AppColors.danger,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Web notifications inbox backed by [NotificationRepository].
class WebNotificationsView extends StatefulWidget {
  const WebNotificationsView({super.key});

  @override
  State<WebNotificationsView> createState() => _WebNotificationsViewState();
}

class _WebNotificationsViewState extends State<WebNotificationsView> {
  int _retryNonce = 0;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final repo = deps.notificationRepository;
    final user = deps.authRepository.currentUser;
    final isPremium = SubscriptionScope.maybeOf(context)?.isPremium ?? false;

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(title: const Text('Notifications')),
      body: user == null
          ? const ScholarBirdStateView.empty(
              icon: Icons.notifications_none_outlined,
              title: 'Sign In Required',
              message: 'Your account notifications will appear here.',
            )
          : repo == null
              ? const ScholarBirdStateView.empty(
                  icon: Icons.notifications_none_outlined,
                  title: 'No Notifications Yet',
                  message: 'Important updates and reminders will appear here.',
                )
              : StreamBuilder<UserProfile?>(
                  key: ValueKey(_retryNonce),
                  stream: deps.userRepository.watchProfile(user.uid),
                  builder: (_, profileSnap) {
                    final country = profileSnap.data?.country ?? '';
                    return StreamBuilder<Set<String>>(
                      stream: repo.watchReadIds(user.uid),
                      builder: (_, readsSnap) {
                        final readIds = readsSnap.data ?? const <String>{};
                        return StreamBuilder<List<AppNotification>>(
                          stream: repo.watchNotifications(),
                          builder: (_, snap) {
                            if (snap.hasError) {
                              return ScholarBirdStateView.error(
                                message: 'Could not load notifications.',
                                onAction: () => setState(() => _retryNonce++),
                              );
                            }
                            if (snap.connectionState ==
                                ConnectionState.waiting) {
                              return const ScholarBirdStateView.loading(
                                message: 'Loading notifications…',
                              );
                            }
                            final items =
                                (snap.data ?? const <AppNotification>[])
                                    .where((n) => n.matchesUser(
                                          uid: user.uid,
                                          email: user.email,
                                          isPremium: isPremium,
                                          country: country,
                                        ))
                                    .toList();
                            if (items.isEmpty) {
                              return const ScholarBirdStateView.empty(
                                icon: Icons.notifications_none_outlined,
                                title: 'No Notifications Yet',
                                message:
                                    'You will see important updates and reminders here.',
                              );
                            }

                            return Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 820),
                                child: ListView.separated(
                                  padding: const EdgeInsets.all(20),
                                  itemCount: items.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (_, idx) {
                                    final item = items[idx];
                                    final isRead = readIds.contains(item.id);
                                    return Card(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () => repo.markAsRead(
                                          user.uid,
                                          item.id,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      item.title.isEmpty
                                                          ? 'ScholarBird Update'
                                                          : item.title,
                                                      style: AppText.title,
                                                    ),
                                                  ),
                                                  if (!isRead)
                                                    const ScholarBirdStatusBadge(
                                                      label: 'New',
                                                      tone:
                                                          ScholarBirdTone.info,
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                item.body,
                                                style: AppText.body,
                                              ),
                                              if (item
                                                  .actionUrl.isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                TextButton.icon(
                                                  onPressed: () {
                                                    repo.markAsRead(
                                                      user.uid,
                                                      item.id,
                                                    );
                                                    final uri = Uri.tryParse(
                                                        item.actionUrl);
                                                    if (uri != null &&
                                                        uri.scheme
                                                                .toLowerCase() ==
                                                            'https') {
                                                      launchUrl(uri);
                                                    }
                                                  },
                                                  icon: const Icon(
                                                    Icons.open_in_new,
                                                    size: 16,
                                                  ),
                                                  label:
                                                      const Text('Open Link'),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
    );
  }
}

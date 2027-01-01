import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_theme_mode.dart';
import '../models/notification_models.dart';
import '../providers/notification_providers.dart';
import '../providers/services_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/grouped_card.dart';
import '../widgets/section_header.dart';
import '../widgets/security_settings_section.dart';
import '../widgets/status_badge.dart';
import 'diary_home_screen.dart';
import 'focus_timer_screen.dart';

/// Redesigned Settings screen with logical grouping, progressive disclosure for
/// advanced notification controls, live security status, and DayForge branding.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themePreference = ref.watch(themePreferenceProvider);
    final notificationPrefs = ref.watch(notificationPreferencesProvider).value ??
        NotificationPreferences.defaults;
    final permissionState = ref.watch(notificationPermissionProvider).value ??
        NotificationPermissionState.unavailable;
    final notificationController = ref.read(notificationControllerProvider);
    final capabilities = ref.watch(securityCapabilitiesProvider);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
          children: [
            // 1. Appearance
            const SectionHeader(title: 'Appearance'),
            const SizedBox(height: AppSpacing.xs),
            Card(
              child: Padding(
                padding: AppSpacing.cardPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Theme', style: textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Saved locally on your device. Dark mode uses deep navy '
                      'surfaces with forge amber accents.',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<AppThemePreference>(
                        segments: const [
                          ButtonSegment(
                            value: AppThemePreference.system,
                            label: Text('System'),
                            icon: Icon(Icons.brightness_auto_rounded, size: 16),
                          ),
                          ButtonSegment(
                            value: AppThemePreference.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_rounded, size: 16),
                          ),
                          ButtonSegment(
                            value: AppThemePreference.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_rounded, size: 16),
                          ),
                        ],
                        selected: {themePreference},
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            ref
                                .read(themePreferenceProvider.notifier)
                                .setPreference(selection.first);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // 2. Notifications (progressive disclosure)
            const SectionHeader(title: 'Notifications'),
            const SizedBox(height: AppSpacing.xs),
            GroupedCard(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_outlined),
                  title: const Text('Enable notifications'),
                  subtitle: const Text(
                    'Master switch for all local DayForge alerts.',
                  ),
                  value: notificationPrefs.masterEnabled,
                  onChanged: (value) => notificationController.savePreferences(
                    notificationPrefs.copyWith(masterEnabled: value),
                  ),
                ),
                ExpansionTile(
                  leading: const Icon(Icons.tune_rounded),
                  title: Text(
                    'Reminder preferences',
                    style: textTheme.titleSmall,
                  ),
                  subtitle: Text(
                    'Habits, deadlines, privacy & permissions (${permissionState.label})',
                    style: textTheme.bodySmall,
                  ),
                  children: [
                    const Divider(),
                    SwitchListTile(
                      title: const Text('Habit reminders'),
                      subtitle: const Text(
                        'Scheduled only on active, non-paused habit days.',
                      ),
                      value: notificationPrefs.habitRemindersEnabled,
                      onChanged: notificationPrefs.masterEnabled
                          ? (value) => notificationController.savePreferences(
                                notificationPrefs.copyWith(
                                  habitRemindersEnabled: value,
                                ),
                              )
                          : null,
                    ),
                    const Divider(),
                    SwitchListTile(
                      title: const Text('Task deadline reminders'),
                      subtitle: const Text(
                        'Alert before open task deadlines (skipped when done or cancelled).',
                      ),
                      value: notificationPrefs.taskRemindersEnabled,
                      onChanged: notificationPrefs.masterEnabled
                          ? (value) => notificationController.savePreferences(
                                notificationPrefs.copyWith(
                                  taskRemindersEnabled: value,
                                ),
                              )
                          : null,
                    ),
                    const Divider(),
                    SwitchListTile(
                      title: const Text('Focus timer alerts'),
                      subtitle: const Text(
                        'Optional notification when a focus or break timer ends.',
                      ),
                      value:
                          notificationPrefs.focusCompletionNotificationEnabled,
                      onChanged: notificationPrefs.masterEnabled
                          ? (value) => notificationController.savePreferences(
                                notificationPrefs.copyWith(
                                  focusCompletionNotificationEnabled: value,
                                ),
                              )
                          : null,
                    ),
                    const Divider(),
                    SwitchListTile(
                      title: const Text('Hide sensitive content in alerts'),
                      subtitle: const Text(
                        'Uses generic titles and bodies so habit and task names '
                        'are not stored in Android\'s plaintext notification '
                        'cache or shown on lock screens. Turned on automatically '
                        'when enabling PIN lock.',
                      ),
                      value: notificationPrefs.hideSensitiveContent,
                      onChanged: notificationPrefs.masterEnabled
                          ? (value) => notificationController.savePreferences(
                                notificationPrefs.copyWith(
                                  hideSensitiveContent: value,
                                ),
                              )
                          : null,
                    ),
                    const Divider(),
                    Padding(
                      padding: AppSpacing.cardPadding,
                      child: DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue:
                            notificationPrefs.defaultTaskReminderMinutes,
                        decoration: const InputDecoration(
                          labelText: 'Default task reminder timing',
                          isDense: true,
                        ),
                        items: [
                          for (final minutes
                              in TaskReminderTiming.defaultChoices)
                            DropdownMenuItem<int>(
                              value: minutes,
                              child: Text(TaskReminderTiming.labelFor(minutes)),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            notificationController.savePreferences(
                              notificationPrefs.copyWith(
                                defaultTaskReminderMinutes: value,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const Divider(),
                    Padding(
                      padding: AppSpacing.cardPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Permission status: ${permissionState.label}',
                            style: textTheme.titleSmall,
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            permissionState == NotificationPermissionState.denied
                                ? 'Notifications are blocked by Android or were '
                                      'denied. Request permission or enable them '
                                      'in system app settings.'
                                : permissionState ==
                                        NotificationPermissionState.unavailable
                                    ? 'Notification permission checks are '
                                          'unavailable on this platform. Android '
                                          'delivery uses inexact alarms and may '
                                          'be delayed by battery optimization.'
                                    : 'Android may still delay reminders due to '
                                          'Doze mode or battery optimization.',
                            style: textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              OutlinedButton(
                                onPressed: () => ref
                                    .read(
                                      notificationPermissionProvider.notifier,
                                    )
                                    .request(),
                                child: const Text('Request permission'),
                              ),
                              FilledButton.tonal(
                                onPressed: () async {
                                  await notificationController
                                      .sendTestNotification();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Test notification triggered.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: const Text('Send test notification'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            // 3. Focus & Journal shortcuts
            const SectionHeader(title: 'Focus & Journal'),
            const SizedBox(height: AppSpacing.xs),
            GroupedCard(
              children: [
                ListTile(
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: AppRadii.control,
                    ),
                    child: Icon(
                      Icons.timer_outlined,
                      size: AppIconSizes.md,
                      color: colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    'Focus timer preferences',
                    style: textTheme.titleSmall,
                  ),
                  subtitle: Text(
                    'Configure Pomodoro cycles, breaks, and custom durations.',
                    style: textTheme.bodySmall,
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: AppIconSizes.sm,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FocusTimerScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainer,
                      borderRadius: AppRadii.control,
                    ),
                    child: Icon(
                      Icons.menu_book_outlined,
                      size: AppIconSizes.md,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  title: Text('My Diary', style: textTheme.titleSmall),
                  subtitle: Text(
                    'Private offline journal with calendar & on-device voice input.',
                    style: textTheme.bodySmall,
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: AppIconSizes.sm,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DiaryHomeScreen(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            // 4. Security & Backup
            const SecuritySettingsSection(),
            const SizedBox(height: AppSpacing.xl),

            // 5. Honest security & privacy status
            const SectionHeader(title: 'Security & privacy status'),
            const SizedBox(height: AppSpacing.xs),
            GroupedCard(
              children: [
                for (final cap in capabilities)
                  Padding(
                    padding: AppSpacing.cardPadding,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(cap.title, style: textTheme.titleSmall),
                              const SizedBox(height: 3),
                              Text(cap.description, style: textTheme.bodySmall),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        StatusBadge(state: cap.state),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            // 6. About DayForge
            const SectionHeader(title: 'About'),
            const SizedBox(height: AppSpacing.xs),
            Card(
              child: Padding(
                padding: AppSpacing.cardPadding,
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      child: Image.asset(
                        'assets/branding/dayforge_icon.png',
                        width: 44,
                        height: 44,
                        errorBuilder: (_, _, _) => Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: Icon(
                            Icons.local_fire_department_rounded,
                            size: AppIconSizes.lg,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('DayForge', style: textTheme.titleMedium),
                          Text(
                            'Your life, organized.',
                            style: textTheme.labelMedium?.copyWith(
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Version 1.0.0 • Offline-first local productivity app',
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

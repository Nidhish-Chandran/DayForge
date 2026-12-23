import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_theme_mode.dart';
import '../models/notification_models.dart';
import '../providers/notification_providers.dart';
import '../providers/services_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/section_header.dart';
import '../widgets/security_settings_section.dart';
import '../widgets/status_badge.dart';

/// Settings screen providing persistent theme selection and honest privacy &
/// security implementation status.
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const SectionHeader(title: 'Appearance'),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Theme', style: textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(
                      'Saved locally on your device. Dark mode uses charcoal '
                      'surfaces with subtle green accents.',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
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
            const SizedBox(height: 24),
            const SectionHeader(title: 'Notifications'),
            const SizedBox(height: 10),
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    title: const Text('Enable notifications'),
                    subtitle: const Text(
                      'Master switch for all local DayForge alerts.',
                    ),
                    value: notificationPrefs.masterEnabled,
                    onChanged: (value) => notificationController.savePreferences(
                      notificationPrefs.copyWith(masterEnabled: value),
                    ),
                  ),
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
                    value: notificationPrefs.focusCompletionNotificationEnabled,
                    onChanged: notificationPrefs.masterEnabled
                        ? (value) => notificationController.savePreferences(
                              notificationPrefs.copyWith(
                                focusCompletionNotificationEnabled: value,
                              ),
                            )
                        : null,
                  ),
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: DropdownButtonFormField<int>(
                      initialValue: notificationPrefs.defaultTaskReminderMinutes,
                      decoration: const InputDecoration(
                        labelText: 'Default task reminder timing',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final minutes in TaskReminderTiming.defaultChoices)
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
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Permission status: ${permissionState.label}',
                          style: textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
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
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () => ref
                                  .read(notificationPermissionProvider.notifier)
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
            ),
            const SizedBox(height: 24),
            const SecuritySettingsSection(),
            const SizedBox(height: 24),
            const SectionHeader(title: 'Security & privacy status'),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < capabilities.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  capabilities[i].title,
                                  style: textTheme.titleSmall,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  capabilities[i].description,
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          StatusBadge(state: capabilities[i].state),
                        ],
                      ),
                    ),
                    if (i < capabilities.length - 1) const Divider(),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            const SectionHeader(title: 'About'),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.shield_outlined,
                        size: 20,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('DayForge', style: textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(
                            'Version 1.0.0 • Offline-first foundation build',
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

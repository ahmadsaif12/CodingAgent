import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/config/app_config.dart';
import '../../core/update/update_prompt.dart';
import '../../providers/chat_provider.dart';
import '../../providers/theme_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final chat = ref.watch(chatProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
          RadioGroup<ThemeMode>(
            groupValue: themeMode,
            onChanged: (v) {
              if (v != null) ref.read(themeModeProvider.notifier).set(v);
            },
            child: const Column(
              children: [
                RadioListTile<ThemeMode>(
                  value: ThemeMode.system,
                  title: Text('System'),
                ),
                RadioListTile<ThemeMode>(
                  value: ThemeMode.light,
                  title: Text('Light'),
                ),
                RadioListTile<ThemeMode>(
                  value: ThemeMode.dark,
                  title: Text('Dark'),
                ),
              ],
            ),
          ),
          const Divider(height: 32),
          Text('AI model', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (chat.models.isEmpty)
            const Text('No model list loaded yet — the backend default model will be used.')
          else
            DropdownButtonFormField<String?>(
              initialValue: chat.selectedModel,
              decoration: const InputDecoration(labelText: 'Default model'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Backend default')),
                ...chat.models.map((m) => DropdownMenuItem<String?>(value: m.modelId, child: Text(m.label))),
              ],
              onChanged: (v) => ref.read(chatProvider.notifier).setModel(v),
            ),
          const Divider(height: 32),
          Text('Server', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: const Text('API base URL'),
            subtitle: Text(AppConfig.apiBaseUrl),
          ),
          const Text(
            'This URL is baked into the app at build time (API_BASE_URL). '
            'Settings → Check for updates installs a newer build with the latest URL.',
          ),
          const Divider(height: 32),
          Text('App updates', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snapshot) => ListTile(
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('Check for updates'),
              subtitle: Text(snapshot.hasData
                  ? 'Current version ${snapshot.data!.version}+${snapshot.data!.buildNumber}'
                  : 'Current version'),
              onTap: () => checkForUpdatesNow(context),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/auth_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _fullName = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _currentPw = TextEditingController();
  final _newPw = TextEditingController();
  bool _initialized = false;

  @override
  void dispose() {
    for (final c in [_fullName, _username, _email, _currentPw, _newPw]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    if (!_initialized && user != null) {
      _fullName.text = user.fullName;
      _username.text = user.username;
      _email.text = user.email;
      _initialized = true;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: CircleAvatar(
              radius: 36,
              child: Text(user?.displayName.isNotEmpty == true ? user!.displayName[0].toUpperCase() : '?',
                  style: const TextStyle(fontSize: 28)),
            ),
          ),
          const SizedBox(height: 16),
          if (auth.error != null) ...[
            Text(auth.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 12),
          ],
          TextField(controller: _fullName, decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 12),
          TextField(controller: _username, decoration: const InputDecoration(labelText: 'Username')),
          const SizedBox(height: 12),
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: auth.busy
                ? null
                : () async {
                    final ok = await ref.read(authProvider.notifier).updateProfile(
                          fullName: _fullName.text.trim(),
                          username: _username.text.trim(),
                          email: _email.text.trim(),
                        );
                    if (ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated')));
                    }
                  },
            child: const Text('Save profile'),
          ),
          const Divider(height: 40),
          Text('Change password', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          TextField(
            controller: _currentPw,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _newPw,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password (min 8 chars)'),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: auth.busy
                ? null
                : () async {
                    if (_newPw.text.length < 8) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('New password must be at least 8 characters')));
                      return;
                    }
                    final ok = await ref.read(authProvider.notifier).changePassword(_currentPw.text, _newPw.text);
                    if (ok && context.mounted) {
                      _currentPw.clear();
                      _newPw.clear();
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('Password changed')));
                    }
                  },
            child: const Text('Change password'),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () async {
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            },
            icon: const Icon(Icons.logout),
            label: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isRegister = false;
  bool _obscure = true;
  final _fullName = TextEditingController();
  final _username = TextEditingController();
  final _identifier = TextEditingController(); 
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    for (final c in [_fullName, _username, _identifier, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  String? _emailValidator(String? v) {
    final err = _required(v);
    if (err != null) return err;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())) return 'Enter a valid email';
    return null;
  }

  String? _passwordValidator(String? v) {
    if (_required(v) != null) return 'Required';
    if (v!.length < 8) return 'At least 8 characters';
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final notifier = ref.read(authProvider.notifier);
    if (_isRegister) {
      final ok = await notifier.register(
        fullName: _fullName.text.trim(),
        username: _username.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
      );
      if (ok && mounted) {
        // Back to the login form (not straight into chat), with the new
        // account's email pre-filled so signing in is one step away.
        setState(() {
          _isRegister = false;
          _identifier.text = _email.text.trim();
          _password.clear();
          _confirm.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account created. Please log in.')),
        );
      }
    } else {
      await notifier.login(_identifier.text.trim(), _password.text);
    }
  }

  Future<void> _forgotPassword() async {
    final emailController = TextEditingController();
    final auth = ref.read(authServiceProvider);
    String? uid;
    String? token;
    var message = '';
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Forgot password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emailController,
                decoration: const InputDecoration(labelText: 'Email', hintText: 'you@example.com'),
                keyboardType: TextInputType.emailAddress,
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(message, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              ],
              if (token != null) ...[
                const SizedBox(height: 12),
                const Text('Dev mode: reset token received. Use it below or check your email inbox.'),
                const SizedBox(height: 8),
                Text('uid: $uid\ntoken: $token', style: const TextStyle(fontSize: 11)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Close')),
            if (token == null)
              FilledButton(
                onPressed: () async {
                  try {
                    final data = await auth.requestPasswordReset(emailController.text.trim());
                    setDialogState(() {
                      uid = data['uid']?.toString();
                      token = data['token']?.toString();
                      message = token == null ? (data['detail']?.toString() ?? 'If the account exists, a reset link was sent.') : '';
                    });
                  } catch (e) {
                    setDialogState(() => message = extractErrorMessage(e));
                  }
                },
                child: const Text('Send reset'),
              )
            else ...[
              FilledButton(
                onPressed: () async {
                  final newPassController = TextEditingController();
                  final newPass = await showDialog<String>(
                    context: ctx,
                    builder: (c2) => AlertDialog(
                      title: const Text('Set new password'),
                      content: TextField(
                        controller: newPassController,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'New password (min 8 chars)'),
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c2), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(c2, newPassController.text), child: const Text('Reset')),
                      ],
                    ),
                  );
                  if (newPass != null && newPass.isNotEmpty) {
                    try {
                      await auth.confirmPasswordReset(uid!, token!, newPass);
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      setDialogState(() => message = extractErrorMessage(e));
                    }
                  }
                },
                child: const Text('Set new password'),
              ),
            ],
          ],
        ),
      ),
    );
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password reset. Please log in.')));
    }
  }

  Widget _featureRow(IconData icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.bodyLarge),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    return Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.code, size: 64, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('AI Coding Agent', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text(_isRegister ? 'Create your account' : 'Welcome back',
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 24),
                  if (auth.error != null) ...[
                    MaterialBanner(
                      content: Text(auth.error!),
                      actions: [TextButton(onPressed: () => ref.read(authProvider.notifier).clearError(), child: const Text('Dismiss'))],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_isRegister) ...[
                    TextFormField(
                      controller: _fullName,
                      decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline)),
                      validator: _required,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _username,
                      decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.alternate_email)),
                      validator: _required,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _email,
                      decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                      keyboardType: TextInputType.emailAddress,
                      validator: _emailValidator,
                    ),
                  ] else
                    TextFormField(
                      controller: _identifier,
                      decoration: const InputDecoration(
                          labelText: 'Email or username', prefixIcon: Icon(Icons.person_outline)),
                      validator: _required,
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: _passwordValidator,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  if (_isRegister) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _confirm,
                      obscureText: _obscure,
                      decoration: const InputDecoration(labelText: 'Confirm password', prefixIcon: Icon(Icons.lock_outline)),
                      validator: (v) {
                        if (_required(v) != null) return 'Required';
                        if (v != _password.text) return 'Passwords do not match';
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: auth.busy ? null : _submit,
                    child: auth.busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_isRegister ? 'Register' : 'Login'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => setState(() => _isRegister = !_isRegister),
                    child: Text(_isRegister ? 'Already have an account? Login' : "Don't have an account? Register"),
                  ),
                  if (!_isRegister)
                    TextButton(onPressed: _forgotPassword, child: const Text('Forgot password?')),
                  const SizedBox(height: 28),
                  const Divider(),
                  const SizedBox(height: 16),
                  Text('What you can do', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 12),
                  _featureRow(Icons.code, 'Ask in any language', 'Python, Dart, Java, React, SQL and more'),
                  _featureRow(Icons.image_outlined, 'Upload a picture, ask about it', 'Send a screenshot or code photo — AI answers from it'),
                  _featureRow(Icons.folder_zip_outlined, 'Copy code / download project', 'Single files or a full project as ZIP'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

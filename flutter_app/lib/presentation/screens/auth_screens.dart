import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import '../widgets/ui_components.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _userCtrl = TextEditingController();
  final _currentCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  AppScreen? _lastScreen;

  @override
  void dispose() {
    _userCtrl.dispose();
    _currentCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _resetForScreen(AppScreen current) {
    if (_lastScreen != current) {
      _lastScreen = current;
      _currentCtrl.clear();
      _passCtrl.clear();
      _confirmCtrl.clear();
      if (current == AppScreen.password) {
        _userCtrl.clear();
      }
    }
  }

  Future<void> _submit() async {
    final c = widget.ctrl;
    switch (c.screen) {
      case AppScreen.register:
        await c.register(_userCtrl.text, _passCtrl.text, _confirmCtrl.text);
      case AppScreen.password:
        await c.changePassword(
          _currentCtrl.text,
          _passCtrl.text,
          _confirmCtrl.text,
        );
      case AppScreen.forgot:
        c.showNotice(
          'Password resets require server email/SMS integration. Contact your server host or create a new account.',
        );
      default:
        await c.login(_userCtrl.text, _passCtrl.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    _resetForScreen(c.screen);

    final isReg = c.screen == AppScreen.register;
    final isForgot = c.screen == AppScreen.forgot;
    final isChange = c.screen == AppScreen.password;

    final heading = isReg
        ? 'Create account'
        : isForgot
            ? 'Forgot password?'
            : isChange
                ? 'Change password'
                : 'Log in';

    final buttonLabel = isReg
        ? 'Create Account'
        : isForgot
            ? 'Check recovery options'
            : isChange
                ? 'Save Password'
                : 'Log in';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          eyebrow: 'Player access',
          heading: heading,
          description: isChange
              ? 'Updating your password signs out older sessions securely.'
              : 'Accounts are stored securely with salted scrypt password hashing.',
        ),
        const SizedBox(height: 20),
        PanelCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isChange) ...[
                Text(
                  'Username',
                  style: AppTypography.body(size: 14, weight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _userCtrl,
                  maxLength: 24,
                  textInputAction: TextInputAction.next,
                  style: AppTypography.body(size: 16),
                  decoration: const InputDecoration(counterText: ''),
                ),
                const SizedBox(height: 16),
              ],
              if (isChange) ...[
                PasswordField(
                  label: 'Current password',
                  controller: _currentCtrl,
                ),
                const SizedBox(height: 16),
              ],
              if (!isForgot) ...[
                PasswordField(
                  label: isChange ? 'New password' : 'Password',
                  controller: _passCtrl,
                  textInputAction:
                      isReg || isChange ? TextInputAction.next : TextInputAction.done,
                  onSubmitted: isReg || isChange ? null : _submit,
                ),
                const SizedBox(height: 16),
              ],
              if (isReg || isChange) ...[
                PasswordField(
                  label: 'Confirm password',
                  controller: _confirmCtrl,
                  textInputAction: TextInputAction.done,
                  onSubmitted: _submit,
                ),
                const SizedBox(height: 16),
              ],
              if (c.error.isNotEmpty) ...[
                Text(
                  c.error,
                  style: AppTypography.body(size: 14, color: AppColors.hotSoft),
                ),
                const SizedBox(height: 12),
              ],
              HotButton(
                label: c.busy ? 'Please wait…' : buttonLabel,
                onPressed: c.busy ? null : _submit,
              ),
              const SizedBox(height: 10),
              if (c.screen == AppScreen.login)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    HotButton(
                      label: 'Create Account',
                      variant: HotButtonVariant.quiet,
                      expand: false,
                      onPressed: () => c.go(AppScreen.register),
                    ),
                    HotButton(
                      label: 'Forgot Password',
                      variant: HotButtonVariant.quiet,
                      expand: false,
                      onPressed: () => c.go(AppScreen.forgot),
                    ),
                    HotButton(
                      label: 'Back to Home',
                      variant: HotButtonVariant.quiet,
                      expand: false,
                      onPressed: () => c.go(AppScreen.home),
                    ),
                  ],
                )
              else
                HotButton(
                  label: isChange ? 'Back to Profile' : 'Back to Login',
                  variant: HotButtonVariant.quiet,
                  onPressed: () => c.go(isChange ? AppScreen.profile : AppScreen.login),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

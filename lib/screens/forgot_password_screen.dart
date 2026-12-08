import 'dart:async';

import 'package:flutter/services.dart' show SystemChrome, SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../models/app_user.dart';
import '../services/api_client.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_field.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  int _step = 1;
  bool _changeMode = false;
  bool _hidePassword = true;
  bool _hideConfirm = true;
  bool _busy = false;
  String? _error;
  String? _info;
  AuthSession? _session;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _useLightBackgroundStatusBar() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
    );
  }

  String? _emailError() {
    final email = _emailController.text.trim();
    if (email.isEmpty) return 'Enter your email address';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    final error = _emailError();
    if (error != null) {
      setState(() {
        _error = error;
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await ApiClient.instance.requestPasswordReset(_emailController.text);
      if (!mounted) return;
      setState(() {
        _step = 2;
        _info = 'If that email has a ParkMate account, a 6-digit code is on '
            'its way. It expires in 10 minutes.';
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not send the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendCode() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiClient.instance.requestPasswordReset(_emailController.text);
      if (mounted) {
        setState(() => _info = 'A new code is on its way. Check your inbox.');
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not resend the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_busy) return;
    final otp = _otpController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() {
        _error = 'Enter the 6-digit code from your email';
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final session = await ApiClient.instance.verifyPasswordResetOtp(
        email: _emailController.text,
        otp: otp,
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _step = 3;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not verify the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updatePassword() async {
    if (_busy) return;
    final password = _passwordController.text;
    if (password.length < 8) {
      setState(() {
        _error = 'Use at least 8 characters';
        _info = null;
      });
      return;
    }
    if (password != _confirmController.text) {
      setState(() {
        _error = 'Passwords do not match';
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await ApiClient.instance.changePassword(password);
      if (!mounted) return;
      _enterApp();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not update your password. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _enterApp() {
    final session = _session;
    if (session == null) return;
    unawaited(PushService.instance.syncToken());
    _useLightBackgroundStatusBar();
    Navigator.of(context).pushNamedAndRemoveUntil(
      session.user.role == 'admin'
          ? '/admin'
          : session.user.role == 'provider'
          ? '/provider'
          : '/home',
      (_) => false,
      arguments: session.user.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _buildHero(context),
              Transform.translate(
                offset: const Offset(0, -34),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: _buildCard(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 26),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(10, topInset + 8, 22, 56),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.tealDark, AppColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Reset your password',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'We email a 6-digit code to confirm it is really you.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.07),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepTitle(context),
          const SizedBox(height: 20),
          ..._buildStepBody(context),
        ],
      ),
    );
  }

  Widget _buildStepTitle(BuildContext context) {
    final title = switch (_step) {
      1 => 'Find your account',
      2 => 'Enter your code',
      _ => 'You are signed in',
    };
    final icon = switch (_step) {
      1 => Icons.alternate_email_rounded,
      2 => Icons.mark_email_read_outlined,
      _ => Icons.lock_open_rounded,
    };
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontSize: 24,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.mint,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: AppColors.tealDark, size: 20),
        ),
      ],
    );
  }

  List<Widget> _buildStepBody(BuildContext context) {
    return switch (_step) {
      1 => _buildEmailStep(),
      2 => _buildOtpStep(),
      _ => _buildChoiceStep(),
    };
  }

  List<Widget> _buildEmailStep() {
    return [
      const Text(
        'Use the email address your ParkMate account was created with.',
        style: TextStyle(
          color: AppColors.secondaryText,
          fontSize: 13.5,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 18),
      AuthField(
        label: 'Email address',
        hint: 'you@example.com',
        controller: _emailController,
        icon: Icons.mail_outline_rounded,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _sendCode(),
      ),
      ..._buildMessageBox(),
      const SizedBox(height: 22),
      _primaryButton(label: 'Send code', onPressed: _sendCode),
      const SizedBox(height: 10),
      Center(
        child: TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Back to sign in'),
        ),
      ),
    ];
  }

  List<Widget> _buildOtpStep() {
    return [
      Text(
        'We sent a code to ${_emailController.text.trim()}.',
        style: const TextStyle(
          color: AppColors.secondaryText,
          fontSize: 13.5,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 18),
      AuthField(
        label: '6-digit code',
        hint: '123456',
        controller: _otpController,
        icon: Icons.pin_outlined,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _verifyCode(),
      ),
      ..._buildMessageBox(),
      const SizedBox(height: 22),
      _primaryButton(label: 'Verify code', onPressed: _verifyCode),
      const SizedBox(height: 4),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: _busy ? null : _resendCode,
            child: const Text('Resend code'),
          ),
          const Text('•', style: TextStyle(color: AppColors.secondaryText)),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _step = 1;
                    _error = null;
                    _info = null;
                    _otpController.clear();
                  }),
            child: const Text('Change email'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildChoiceStep() {
    if (!_changeMode) {
      return [
        Text(
          'Signed in as ${_session?.user.email ?? _emailController.text.trim()}. '
          'You can set a new password now, or keep your current one.',
          style: const TextStyle(
            color: AppColors.secondaryText,
            fontSize: 13.5,
            height: 1.5,
          ),
        ),
        ..._buildMessageBox(),
        const SizedBox(height: 22),
        _primaryButton(label: 'Continue to ParkMate', onPressed: _enterApp),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => setState(() {
              _changeMode = true;
              _error = null;
              _info = null;
            }),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.ink,
              side: const BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Change my password',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
            ),
          ),
        ),
      ];
    }
    return [
      const Text(
        'Choose a new password for your account.',
        style: TextStyle(
          color: AppColors.secondaryText,
          fontSize: 13.5,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 18),
      AuthField(
        label: 'New password',
        hint: 'At least 8 characters',
        controller: _passwordController,
        icon: Icons.lock_outline_rounded,
        obscureText: _hidePassword,
        textInputAction: TextInputAction.next,
        suffixIcon: IconButton(
          tooltip: _hidePassword ? 'Show password' : 'Hide password',
          onPressed: () => setState(() => _hidePassword = !_hidePassword),
          icon: Icon(
            _hidePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
          ),
        ),
      ),
      const SizedBox(height: 17),
      AuthField(
        label: 'Confirm new password',
        hint: 'Enter it again',
        controller: _confirmController,
        icon: Icons.lock_reset_rounded,
        obscureText: _hideConfirm,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _updatePassword(),
        suffixIcon: IconButton(
          tooltip: _hideConfirm ? 'Show password' : 'Hide password',
          onPressed: () => setState(() => _hideConfirm = !_hideConfirm),
          icon: Icon(
            _hideConfirm
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
          ),
        ),
      ),
      ..._buildMessageBox(),
      const SizedBox(height: 22),
      _primaryButton(label: 'Update password', onPressed: _updatePassword),
      const SizedBox(height: 10),
      Center(
        child: TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _changeMode = false;
                  _error = null;
                  _info = null;
                }),
          child: const Text('Keep my current password'),
        ),
      ),
    ];
  }

  List<Widget> _buildMessageBox() {
    return [
      if (_info != null) ...[
        const SizedBox(height: 15),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.mint,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.teal.withValues(alpha: 0.35)),
          ),
          child: Text(
            _info!,
            style: const TextStyle(
              color: AppColors.tealDark,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 15),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1F0),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFFF3C6C1)),
          ),
          child: Text(
            _error!,
            style: const TextStyle(
              color: Color(0xFF8A352F),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    ];
  }

  Widget _primaryButton({required String label, required VoidCallback onPressed}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _busy ? null : onPressed,
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );
  }
}

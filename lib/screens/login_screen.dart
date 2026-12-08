import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart' show SystemChrome, SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../services/api_client.dart';
import '../services/push_service.dart';
import '../services/saved_emails.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  List<String> _savedEmails = const [];
  bool _hidePassword = true;
  bool _submitting = false;
  bool _googleSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailFocus.addListener(_refresh);
    _emailController.addListener(_refresh);
    _loadSavedEmails();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSavedEmails() async {
    final emails = await SavedEmails.load();
    if (!mounted) return;
    setState(() => _savedEmails = emails);
  }

  @override
  void dispose() {
    _emailFocus.removeListener(_refresh);
    _emailController.removeListener(_refresh);
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_submitting || _googleSubmitting) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final session = await ApiClient.instance.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
      unawaited(PushService.instance.syncToken());
      if (!mounted) return;
      await _promptRememberEmail(_emailController.text);
      if (!mounted) return;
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
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not sign in. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  static const String _googleServerClientId =
      '950880398687-mgv2e355eplt2cof0mhff9l1mg4a16us.apps.googleusercontent.com';
  static Future<void>? _googleSignInInit;

  Future<void> _signInWithGoogle() async {
    if (_submitting || _googleSubmitting) return;
    setState(() {
      _googleSubmitting = true;
      _error = null;
    });
    try {
      await Firebase.initializeApp();
      _googleSignInInit ??= GoogleSignIn.instance.initialize(
        serverClientId: _googleServerClientId,
      );
      await _googleSignInInit;
      final account = await GoogleSignIn.instance.authenticate();
      final googleIdToken = account.authentication.idToken;
      if (googleIdToken == null) {
        if (mounted) {
          setState(() => _error = 'Google sign-in did not return a token.');
        }
        return;
      }
      final credential = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: googleIdToken),
      );
      final idToken = await credential.user?.getIdToken();
      if (idToken == null) {
        if (mounted) {
          setState(() => _error = 'Google sign-in did not return a token.');
        }
        return;
      }
      final session = await ApiClient.instance.loginWithGoogle(idToken);
      unawaited(PushService.instance.syncToken());
      if (!mounted) return;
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
    } on GoogleSignInException catch (error) {
      if (!mounted) return;
      if (error.code == GoogleSignInExceptionCode.canceled) {
        setState(() => _error = null);
      } else {
        setState(() => _error = 'Google sign-in failed. Please try again.');
      }
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      if (error.code == 'canceled' || error.code == 'web-context-canceled') {
        setState(() => _error = null);
      } else if (error.code == 'network-request-failed') {
        setState(() => _error = 'No internet connection. Try again.');
      } else {
        setState(
          () => _error = 'Google sign-in failed. Please try again.',
        );
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not sign in with Google. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _googleSubmitting = false);
    }
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email address';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Enter your password';
    if (value.length < 6) return 'Use at least 6 characters';
    return null;
  }

  List<String> get _emailSuggestions {
    final query = _emailController.text.trim().toLowerCase();
    if (query.isEmpty) return _savedEmails;
    return _savedEmails
        .where(
          (email) =>
              email.toLowerCase() != query &&
              email.toLowerCase().contains(query),
        )
        .toList();
  }

  Future<void> _promptRememberEmail(String email) async {
    final value = email.trim();
    if (value.isEmpty || !await SavedEmails.shouldPrompt(value)) return;
    if (!mounted) return;
    final remember = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remember your email?'),
        content: Text(
          'Save $value so you can sign in faster next time? '
          'Your password is never saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (remember == true) {
      await SavedEmails.remember(value);
    } else if (remember == false) {
      await SavedEmails.decline(value);
    }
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
              const _LoginHero(),
              Transform.translate(
                offset: const Offset(0, -34),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 450),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) => Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(0, 20 * (1 - value)),
                            child: child,
                          ),
                        ),
                        child: _formCard(context),
                      ),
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

  Widget _formCard(BuildContext context) {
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
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Welcome back',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontSize: 26),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.waving_hand_rounded,
                    color: AppColors.tealDark,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            const Text(
              'Sign in to continue your parking journey.',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: 13.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            AuthField(
              label: 'Email address',
              hint: 'you@example.com',
              controller: _emailController,
              focusNode: _emailFocus,
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: _validateEmail,
            ),
            if (_emailFocus.hasFocus && _emailSuggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    for (final email in _emailSuggestions)
                      InkWell(
                        onTap: () {
                          _emailController.text = email;
                          _emailController.selection =
                              TextSelection.collapsed(offset: email.length);
                          _emailFocus.unfocus();
                          _passwordFocus.requestFocus();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.mail_outline_rounded,
                                size: 18,
                                color: AppColors.secondaryText,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  email,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.ink,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 17),
            AuthField(
              label: 'Password',
              hint: 'Enter your password',
              controller: _passwordController,
              focusNode: _passwordFocus,
              icon: Icons.lock_outline_rounded,
              obscureText: _hidePassword,
              textInputAction: TextInputAction.done,
              validator: _validatePassword,
              onFieldSubmitted: (_) => _signIn(),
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
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _submitting || _googleSubmitting
                    ? null
                    : () => Navigator.of(context).pushNamed('/forgot'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.tealDark,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Forgot password?',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
            ),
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
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting || _googleSubmitting ? null : _signIn,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Sign in'),
                          SizedBox(width: 9),
                          Icon(Icons.arrow_forward_rounded, size: 19),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(child: Divider(color: AppColors.border)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or',
                    style: TextStyle(
                      color: AppColors.secondaryText.withValues(alpha: 0.9),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: AppColors.border)),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _submitting || _googleSubmitting
                    ? null
                    : _signInWithGoogle,
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.white,
                  foregroundColor: AppColors.ink,
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _googleSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          _GoogleMark(),
                          SizedBox(width: 10),
                          Text(
                            'Continue with Google',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'New to ParkMate? ',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 13,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _useLightBackgroundStatusBar();
                      Navigator.of(context).pushNamed('/register');
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Create an account',
                      style: TextStyle(
                        color: AppColors.tealDark,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoginHero extends StatelessWidget {
  const _LoginHero();

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.tealDark, AppColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: Stack(
        children: [
          Positioned(top: -86, right: -58, child: _ring(236)),
          Positioned(top: 58, right: 22, child: _ring(124)),
          Positioned(
            right: -18,
            bottom: -74,
            child: Text(
              'P',
              style: TextStyle(
                color: AppColors.white.withValues(alpha: 0.08),
                fontSize: 214,
                height: 1,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, topInset + 20, 24, 54),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: const Icon(
                            Icons.local_parking_rounded,
                            color: AppColors.teal,
                            size: 27,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'PARKMATE',
                              style: TextStyle(
                                color: AppColors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'SMART PARKING FINDER',
                              style: TextStyle(
                                color: AppColors.white.withValues(alpha: 0.68),
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    const Text(
                      'Park smarter,\narrive faster.',
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 31,
                        height: 1.12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.9,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Verified parking spots across the country — '
                      'reserve and pay in seconds.',
                      style: TextStyle(
                        color: AppColors.white.withValues(alpha: 0.75),
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ring(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.white.withValues(alpha: 0.08),
          width: 20,
        ),
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 18,
      height: 18,
      child: CustomPaint(painter: _GoogleMarkPainter()),
    );
  }
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(2.1, 2.1, size.width - 4.2, size.height - 4.2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.butt;
    void arc(Color color, double start, double sweep) {
      canvas.drawArc(
        rect,
        start * 3.141592653589793 / 180,
        sweep * 3.141592653589793 / 180,
        false,
        stroke..color = color,
      );
    }

    arc(const Color(0xFF4285F4), -50, 58);
    arc(const Color(0xFF34A853), 8, 92);
    arc(const Color(0xFFFBBC05), 100, 88);
    arc(const Color(0xFFEA4335), 188, 90);

    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.46, size.height / 2 - 1.7, size.width * 0.4, 3.4),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

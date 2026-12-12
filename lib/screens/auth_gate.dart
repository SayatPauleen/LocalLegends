import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/admin_provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import 'admin_screen.dart';
import 'home_shell.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';
import 'signup_screen.dart';
import 'splash_screen.dart';

enum _Stage { welcome, onboarding, login }

/// Shows the right screen for the current session, so no screen has to
/// check auth on its own.
///
/// Revision 2 flow:
///   app start -> Splash (at least 2 s)
///     logged in  -> HomeShell
///     logged out -> Splash with "Let's explore"
///                     -> Onboarding (first time only) -> Sign up / Log in
///                   "I already have an account" -> Log in
///   admins (admins/{uid}) get the admin app instead of HomeShell, and can
///   look at the user app from there ("View as user").
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  static const _onboardingSeenKey = 'onboardingSeen';

  /// How long the splash stays at app start, even when the session loads
  /// faster.
  static const minSplash = Duration(milliseconds: 2000);

  _Stage _stage = _Stage.welcome;
  bool _minSplashDone = false;

  @override
  void initState() {
    super.initState();
    // Keep the splash up long enough to read, so it doesn't just flash.
    Future.delayed(minSplash, () {
      if (mounted) setState(() => _minSplashDone = true);
    });
  }

  Future<void> _explore() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool(_onboardingSeenKey) ?? false;
    if (!mounted) return;
    setState(() => _stage = seen ? _Stage.login : _Stage.onboarding);
  }

  Future<void> _finishOnboarding({required bool openSignup}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingSeenKey, true);
    if (!mounted) return;
    setState(() => _stage = _Stage.login);
    if (openSignup) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SignupScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = context.watch<AuthProvider>().status;

    if (!_minSplashDone || status == AuthStatus.unknown) {
      return const SplashScreen();
    }
    if (status == AuthStatus.authenticated) {
      // After logging out, start again from the splash, not the login form.
      _stage = _Stage.welcome;
      final admin = context.watch<AdminProvider?>();
      // Wait until we know whether this is an admin, so an admin never
      // sees the user app flash first.
      if (admin != null && !admin.checked) return const SplashScreen();
      if (admin != null && admin.isAdmin) {
        return admin.viewingAsUser ? const _UserPeek() : const AdminScreen();
      }
      return const HomeShell();
    }

    switch (_stage) {
      case _Stage.welcome:
        return SplashScreen(
          onExplore: _explore,
          onHaveAccount: () => setState(() => _stage = _Stage.login),
        );
      case _Stage.onboarding:
        return OnboardingScreen(
          onFinish: () => _finishOnboarding(openSignup: true),
          onSkip: () => _finishOnboarding(openSignup: false),
        );
      case _Stage.login:
        return const LoginScreen();
    }
  }
}

/// The user app as an admin sees it, with a bar back to the admin app.
class _UserPeek extends StatelessWidget {
  const _UserPeek();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: AppColors.teal,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  const Icon(Icons.visibility_outlined, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Viewing the app as a user',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: context.read<AdminProvider>().backToAdmin,
                    child: const Text('Back to admin'),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
        // HomeShell keeps its own SafeArea; the bar above already took the top.
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: true, child: const HomeShell()),
        ),
      ],
    );
  }
}

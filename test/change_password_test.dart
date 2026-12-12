import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/providers/auth_provider.dart';
import 'package:local_legends/services/auth_service.dart';
import 'package:local_legends/widgets/change_password_dialog.dart';

/// Stands in for Firebase: knows the current password and records the new one.
class FakeAuthService implements AuthService {
  String password = 'oldpass123';
  bool offline = false;

  @override
  Stream<User?> get authStateChanges => const Stream.empty();

  @override
  User? get currentUser => null;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (offline) throw FirebaseAuthException(code: 'network-request-failed');
    if (currentPassword != password) throw const CurrentPasswordException();
    password = newPassword;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeAuthService service;

  Future<void> openDialog(WidgetTester tester) async {
    service = FakeAuthService();
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(service),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showChangePasswordDialog(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String current, String next, String confirm) async {
    await tester.enterText(find.byKey(const Key('currentPassword')), current);
    await tester.enterText(find.byKey(const Key('newPassword')), next);
    await tester.enterText(find.byKey(const Key('confirmPassword')), confirm);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('the right current password changes it', (tester) async {
    await openDialog(tester);
    await fill(tester, 'oldpass123', 'newpass456', 'newpass456');

    expect(service.password, 'newpass456');
    expect(find.text('Change password'), findsNothing);
    expect(find.text('Password changed.'), findsOneWidget);
  });

  testWidgets('a wrong current password is refused', (tester) async {
    await openDialog(tester);
    await fill(tester, 'wrong999', 'newpass456', 'newpass456');

    expect(service.password, 'oldpass123');
    expect(find.text('Your current password is incorrect.'), findsOneWidget);
  });

  testWidgets('new passwords that do not match are not sent', (tester) async {
    await openDialog(tester);
    await fill(tester, 'oldpass123', 'newpass456', 'newpass457');

    expect(service.password, 'oldpass123');
    expect(find.text('The passwords do not match.'), findsOneWidget);
  });

  testWidgets('a weak new password is not sent', (tester) async {
    await openDialog(tester);
    await fill(tester, 'oldpass123', 'short', 'short');

    expect(service.password, 'oldpass123');
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
  });

  testWidgets('no internet shows a message and keeps the dialog open', (tester) async {
    await openDialog(tester);
    service.offline = true;
    await fill(tester, 'oldpass123', 'newpass456', 'newpass456');

    expect(find.text('No internet connection. Check your network and try again.'), findsOneWidget);
    expect(find.text('Change password'), findsOneWidget);
  });
}

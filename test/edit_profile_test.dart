import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/providers/auth_provider.dart';
import 'package:local_legends/services/auth_service.dart';
import 'package:local_legends/utils/validators.dart';
import 'package:local_legends/widgets/edit_profile_dialog.dart';

/// Stands in for Firebase: records the saved name, or fails on purpose.
class FakeAuthService implements AuthService {
  String? savedName;
  bool fail = false;

  @override
  Stream<User?> get authStateChanges => const Stream.empty();

  @override
  User? get currentUser => null;

  @override
  Future<void> updateDisplayName(String name) async {
    if (fail) throw FirebaseAuthException(code: 'network-request-failed');
    savedName = name.trim();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('name: 2 to 40 characters', () {
    expect(Validators.name('Pauleen'), isNull);
    expect(Validators.name('a' * 40), isNull);
    expect(Validators.name('a' * 41), isNotNull);
    expect(Validators.name(' '), isNotNull);
  });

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
                onPressed: () => showEditProfileDialog(context, currentName: 'Pauleen'),
                child: const Text('edit'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
  }

  testWidgets('saving a new name shows "Profile updated."', (tester) async {
    await openDialog(tester);
    expect(find.text('Edit profile'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '  Paula S. ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(service.savedName, 'Paula S.');
    expect(find.text('Edit profile'), findsNothing);
    expect(find.text('Profile updated.'), findsOneWidget);
  });

  testWidgets('an empty name is not saved', (tester) async {
    await openDialog(tester);
    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(service.savedName, isNull);
  });

  testWidgets('a failed save keeps the dialog open with the error', (tester) async {
    await openDialog(tester);
    service.fail = true;
    await tester.enterText(find.byType(TextFormField), 'Paula');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Edit profile'), findsOneWidget);
    expect(find.text(AuthProvider.messageForCode('network-request-failed')), findsOneWidget);
    expect(find.text('Profile updated.'), findsNothing);
  });
}

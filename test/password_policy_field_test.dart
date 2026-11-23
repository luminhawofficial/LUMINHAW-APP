import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luminhaw/core/widgets/password_policy_field.dart';

void main() {
  testWidgets('shows live requirements and supports password visibility', (
    tester,
  ) async {
    final password = TextEditingController();
    addTearDown(password.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasswordPolicyField(controller: password, label: 'Password'),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), 'Luminhaw2026');
    await tester.pump();

    expect(find.text('One uppercase letter (A–Z)'), findsOneWidget);
    expect(find.text('One special character (!@#\$%^&*)'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).obscureText,
      isTrue,
    );

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).obscureText,
      isFalse,
    );
  });

  testWidgets('shows matching confirmation as the value changes', (
    tester,
  ) async {
    final password = TextEditingController(text: 'Luminhaw@2026');
    final confirmation = TextEditingController();
    addTearDown(password.dispose);
    addTearDown(confirmation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasswordPolicyField(
            controller: confirmation,
            confirmationOf: password,
            label: 'Confirm password',
          ),
        ),
      ),
    );

    expect(find.text('Enter the same password again'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Luminhaw@2026');
    await tester.pump();
    expect(find.text('Passwords match'), findsOneWidget);
  });

  testWidgets(
    'password visibility toggles independently without clearing text',
    (tester) async {
      final password = TextEditingController();
      final confirmation = TextEditingController();
      addTearDown(password.dispose);
      addTearDown(confirmation.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PasswordPolicyField(
                  controller: password,
                  label: 'New Password',
                ),
                PasswordPolicyField(
                  controller: confirmation,
                  confirmationOf: password,
                  label: 'Confirm New Password',
                ),
              ],
            ),
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'New Password'),
        'Luminhaw@2026',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm New Password'),
        'Luminhaw@2026',
      );
      await tester.pump();

      final fields = tester.widgetList<EditableText>(find.byType(EditableText));
      expect(fields.map((field) => field.obscureText), everyElement(isTrue));

      await tester.tap(find.byTooltip('Show password').first);
      await tester.pump();

      final changedFields = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .toList();
      expect(changedFields[0].obscureText, isFalse);
      expect(changedFields[1].obscureText, isTrue);
      expect(password.text, 'Luminhaw@2026');
      expect(confirmation.text, 'Luminhaw@2026');
    },
  );

  testWidgets('confirmation validation requires an exact match', (
    tester,
  ) async {
    final formKey = GlobalKey<FormState>();
    final password = TextEditingController(text: 'Luminhaw@2026');
    final confirmation = TextEditingController(text: 'Luminhaw@2026!');
    addTearDown(password.dispose);
    addTearDown(confirmation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: formKey,
            child: PasswordPolicyField(
              controller: confirmation,
              confirmationOf: password,
              label: 'Confirm New Password',
            ),
          ),
        ),
      ),
    );

    expect(formKey.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);

    confirmation.text = password.text;
    expect(formKey.currentState!.validate(), isTrue);
  });
}

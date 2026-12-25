import 'package:dev_path/screens/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('splash screen shows Learning Path branding', (tester) async {
    const splashChannel = MethodChannel('flutter_native_splash');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      splashChannel,
      (_) async => null,
    );

    await tester.pumpWidget(
      const MaterialApp(home: SplashScreen()),
    );
    await tester.pump();

    expect(find.text('Learning Path'), findsOneWidget);
    expect(
      find.text('Learn Skills • Build Projects • Master Tech'),
      findsOneWidget,
    );

    // Dispose before its delayed auth navigation is due.
    await tester.pumpWidget(const SizedBox.shrink());
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      splashChannel,
      null,
    );
  });
}

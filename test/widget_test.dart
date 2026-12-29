import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reel_studio/app.dart';
import 'package:reel_studio/features/editor/presentation/editor_page.dart';

void main() {
  testWidgets('signed-out app shows the landing page', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ReelStudioApp()));
    await tester.pumpAndSettle();
    expect(find.text('Reel Studio'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.text('Terms'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Email'), findsOneWidget);
  });


  testWidgets('editor starts empty', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: EditorPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reel Studio'), findsOneWidget);
    expect(find.text('Add a video or image to start editing'), findsOneWidget);
    expect(find.text('Add video'), findsOneWidget);
  });
}

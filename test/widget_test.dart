import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reel_studio/app.dart';

void main() {
  testWidgets('editor starts empty', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ReelStudioApp()));
    await tester.pumpAndSettle();
    expect(find.text('Reel Studio'), findsOneWidget);
    expect(find.text('Add a video or image to start editing'), findsOneWidget);
    expect(find.text('Add video'), findsOneWidget);
  });
}

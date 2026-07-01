import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibechat/main.dart';

void main() {
  testWidgets('Vibe Space app loads without crash', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: VibeSpaceApp()),
    );
    // Allow async providers to settle
    await tester.pump(const Duration(milliseconds: 500));
  });
}

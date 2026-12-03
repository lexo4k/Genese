import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/widgets/wordmark.dart';

import '../../helpers/helpers.dart';

void main() {
  group('Wordmark', () {
    testWidgets('renders the TelaViva mark', (tester) async {
      await tester.pumpApp(const Wordmark());
      expect(find.byType(Wordmark), findsOneWidget);
    });
  });
}

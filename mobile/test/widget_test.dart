import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:running_track/app.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Menampilkan 4 tab navigasi dan mendukung perpindahan tab', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: RunningTrackApp()));
    await tester.pumpAndSettle();

    expect(find.text('Beranda'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Performa'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Running Track'), findsOneWidget);

    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    expect(find.text('Wizard Training Block'), findsOneWidget);

    await tester.tap(find.text('Performa'));
    await tester.pumpAndSettle();
    expect(find.text('Kurva CTL / ATL / TSB & Rekor PB'), findsOneWidget);

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Tema Gelap (Dark-First)'), findsOneWidget);
  });
}

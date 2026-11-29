import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flower_power/l10n/generated/app_localizations.dart';
import 'package:flower_power/models/source.dart';
import 'package:flower_power/modules/browse/extension/widgets/extension_issue_banner.dart';

void main() {
  Future<void> pump(WidgetTester tester, Object error) => tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: ExtensionIssueBanner(
            error: error,
            source: Source(name: 'Test', lang: 'en'),
            onRetry: (_) {},
          ),
        ),
      ),
    ),
  );

  testWidgets('Cloudflare blocks offer to open the site', (tester) async {
    await pump(
      tester,
      'Failed to bypass Cloudflare.\n\nYou can try to bypass it manually in the webview \n\nstatusCode: 403',
    );
    expect(find.text('Blocked by Cloudflare'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Open site'), findsOneWidget);
  });

  testWidgets('extensions needing setup offer their settings', (tester) async {
    await pump(tester, 'Select library in extension settings \n\nstatusCode: 500');
    expect(find.text('Needs setup'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Open settings'), findsOneWidget);
  });

  testWidgets('a stopped extension server offers the server screen', (
    tester,
  ) async {
    await pump(
      tester,
      'SocketException: Connection refused, address = 127.0.0.1, port = 5000',
    );
    expect(
      find.widgetWithText(FilledButton, 'Extension server'),
      findsOneWidget,
    );
  });

  testWidgets('nothing is shown when there is no fix to offer', (
    tester,
  ) async {
    await pump(tester, "SyntaxError: unexpected token: '<'");
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Extension broken'), findsNothing);
  });
}

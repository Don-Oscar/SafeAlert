import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/app/theme/app_theme.dart';
import 'package:safealert/features/incidents/presentation/report_incident_screen.dart';
import 'fake_incident_services.dart';

Widget reportApp(FakeIncidentServices services) => MaterialApp(
  theme: AppTheme.light,
  locale: const Locale('es'),
  supportedLocales: const [Locale('es')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: ReportIncidentScreen(services: services),
);

Future<void> reveal(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Formulario completo muestra foto, coordenadas y confirmacion con ID',
    (tester) async {
      final services = FakeIncidentServices();
      await tester.pumpWidget(reportApp(services));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Emergencia médica').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('incident_description')),
        'Un reporte de prueba',
      );
      await reveal(tester, find.byKey(const ValueKey('choose_photo')));
      await tester.tap(find.byKey(const ValueKey('choose_photo')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('incident_photo_preview')),
        findsOneWidget,
      );
      await reveal(tester, find.byKey(const ValueKey('get_location')));
      await tester.tap(find.byKey(const ValueKey('get_location')));
      await tester.pumpAndSettle();
      expect(find.text('Latitud: -12.046'), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('publish_incident')));
      await tester.tap(find.byKey(const ValueKey('publish_incident')));
      await tester.pumpAndSettle();
      expect(find.text('Incidente publicado'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('published_incident_id')),
        findsOneWidget,
      );
      expect(services.drafts.single.photo, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Formulario admite 320px, texto al 200% y categoria larga', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(reportApp(FakeIncidentServices()));
    await tester.pumpAndSettle();
    await reveal(tester, find.byType(DropdownButtonFormField<int>));
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riesgo en vía pública o infraestructura').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await reveal(tester, find.byKey(const ValueKey('publish_incident')));
    await tester.tap(find.byKey(const ValueKey('publish_incident')));
    await tester.pumpAndSettle();
    expect(find.text('Describe el incidente.'), findsOneWidget);
    expect(find.byType(Card), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

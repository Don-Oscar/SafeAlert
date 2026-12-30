import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/app/theme/app_theme.dart';
import 'package:safealert/features/auth/application/auth_controller.dart';
import 'package:safealert/features/auth/application/auth_scope.dart';
import 'package:safealert/features/home/presentation/home_screen.dart';
import 'package:safealert/features/incidents/application/incident_live_session.dart';
import 'package:safealert/features/incidents/application/my_alerts_controller.dart';
import 'package:safealert/features/incidents/domain/incident_record.dart';
import 'fake_auth_repository.dart';
import 'fake_incident_map_services.dart';
import 'fake_incident_reader.dart';
import 'incidents_map_screen_test.dart' show MapHarness;

class Feed {
  final callbacks = <void Function(String?)>[];
  int open = 0;
  Future<void> Function() watch(String user, void Function(String?) emit) {
    callbacks.add(emit);
    open++;
    return () async {
      open--;
    };
  }
}

void main() {
  testWidgets(
    'Una sesión comparte el canal y actualiza mapa, ficha, detalle y lista propia',
    (tester) async {
      final repo = FakeAuthRepository()..restored = testProfile;
      final auth = AuthController(
        createRepository: () async => repo,
        configured: true,
      );
      await auth.start();
      addTearDown(() async {
        auth.dispose();
        await repo.changes.close();
      });
      final feed = Feed();
      final services = FakeIncidentMapServices();
      final reader = FakeIncidentReader()..shared = true;
      final map = MapHarness();
      Widget app(String? user) => AuthScope(
        controller: auth,
        child: IncidentLiveSession(
          userId: user,
          watch: feed.watch,
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('es'),
            supportedLocales: const [Locale('es')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: HomeScreen(
              mapServices: services,
              reader: reader,
              mapBuilder: map.build,
            ),
          ),
        ),
      );
      Future<void> flush() async {
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
      }

      Future<void> tap(String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(app(null));
      await tester.pumpAndSettle();
      expect(feed.open, 0);
      await tester.pumpWidget(app('user-1'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(app('user-1'));
      await tester.pumpAndSettle();
      final emit = feed.callbacks.single;
      await tap('nav_myAlerts');
      await tap('nav_incidents');
      final before = services.listCalls;
      services.records = [mapIncident()];
      reader.records = [testIncident(id: 'map-1', userId: 'other')];
      emit('map-1');
      emit('map-1');
      await flush();
      expect(services.listCalls, before + 1);
      expect(map.data.groups.single.hasActive, isTrue);
      await tap('marker_map-1');
      services.records = [mapIncident(status: 'RESUELTA')];
      reader.records = [
        testIncident(id: 'map-1', userId: 'other', status: 'RESUELTA'),
      ];
      emit('map-1');
      await flush();
      expect(map.data.groups.single.hasActive, isFalse);
      expect(find.text('Resuelta'), findsWidgets);
      await tap('open_map_incident');
      expect(find.text('Resuelta'), findsOneWidget);
      final calls = reader.detailCalls;
      emit('another');
      await flush();
      expect(reader.detailCalls, calls);
      reader.records = [
        testIncident(id: 'map-1', userId: 'other'),
        testIncident(id: 'mine', description: 'Mi reporte'),
      ];
      emit('map-1');
      await flush();
      expect(find.text('Activa'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap('nav_myAlerts');
      expect(find.text('Mi reporte'), findsOneWidget);
      expect(
        find.text('Agua saliendo de una tubería en la vereda.'),
        findsNothing,
      );
      reader.records = [testIncident(id: 'mine', status: 'RESUELTA')];
      emit(null);
      await flush();
      expect(find.text('Resuelta'), findsOneWidget);
      expect(feed.open, 1);
      expect(services.locationCalls, 1);
      final count = services.listCalls;
      emit('pending');
      await tester.pumpWidget(app('user-2'));
      await tester.pumpAndSettle();
      emit('stale');
      await flush();
      expect(services.listCalls, count);
      expect(feed.callbacks.length, 2);
      expect(feed.open, 1);
      await tester.pumpWidget(app(null));
      await tester.pump(const Duration(minutes: 2));
      expect(feed.open, 0);
      expect(services.listCalls, count);
      await tester.pumpWidget(app('user-1'));
      await tester.pumpAndSettle();
      feed.callbacks.last('pending');
      await tester.pumpWidget(const SizedBox());
      await flush();
      expect(feed.open, 0);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Un cambio durante carga se recupera y mantiene las páginas consultadas',
    () async {
      final reader = FakeIncidentReader()
        ..records = List.generate(35, (i) => testIncident(id: '$i'));
      final c = MyAlertsController(reader)..setUser('user-1');
      addTearDown(c.dispose);
      await Future<void>.delayed(Duration.zero);
      final pending = Completer<List<IncidentRecord>>();
      reader.pendingList = pending;
      final loading = c.loadMore();
      c.syncLive();
      c.syncLive();
      reader.pendingList = null;
      reader.records[32] = testIncident(id: '32', status: 'RESUELTA');
      pending.complete(reader.records.skip(20).toList());
      await loading;
      await Future<void>.delayed(Duration.zero);
      expect(c.items.length, 35);
      expect(c.items[32].isResolved, isTrue);
      expect(reader.listCalls, 4);
      expect(c.hasMore, isFalse);
    },
  );
}

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> Function() watchSupabaseIncidents(
  String userId,
  void Function(String?) changed,
) {
  final client = Supabase.instance.client;
  final channel = client.channel('safealert-incidents');
  var active = true;
  bool current() => active && client.auth.currentUser?.id == userId;

  Future<void> stop() async {
    if (!active) return;
    active = false;
    await client.removeChannel(channel);
  }

  try {
    for (final event in [
      PostgresChangeEvent.insert,
      PostgresChangeEvent.update,
    ]) {
      channel.onPostgresChanges(
        event: event,
        schema: 'public',
        table: 'incidents',
        select: const ['id'],
        callback: (payload) {
          if (!current()) return;
          final id = payload.newRecord['id'];
          changed(id is String ? id : null);
        },
      );
    }
    channel.subscribe((status, error) {
      if (current() && status == RealtimeSubscribeStatus.subscribed) {
        changed(null);
      }
    });
  } catch (_) {
    unawaited(stop().catchError((Object _) {}));
    rethrow;
  }
  return stop;
}

import 'dart:async';

import 'package:flutter/widgets.dart';

typedef WatchIncidents =
    Future<void> Function() Function(
      String userId,
      void Function(String? id) changed,
    );

/// One owner above the Navigator. Each route only listens to local signals.
class IncidentLiveSession extends StatefulWidget {
  const IncidentLiveSession({
    super.key,
    required this.userId,
    required this.watch,
    required this.child,
  });
  final String? userId;
  final WatchIncidents? watch;
  final Widget child;

  @override
  State<IncidentLiveSession> createState() => _IncidentLiveSessionState();
}

class _IncidentLiveSessionState extends State<IncidentLiveSession>
    with WidgetsBindingObserver {
  final _signals = StreamController<Set<String>>.broadcast();
  final _ids = <String>{};
  bool _resync = false;
  Timer? _batch;
  Future<void> Function()? _stop;
  Future<void> _closing = Future.value();
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _switch();
  }

  @override
  void didUpdateWidget(IncidentLiveSession oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId || oldWidget.watch != widget.watch) {
      _switch();
    }
  }

  void _cancel() {
    _generation++;
    _batch?.cancel();
    _batch = null;
    _ids.clear();
    _resync = false;
    final stop = _stop;
    _stop = null;
    if (stop != null) {
      _closing = stop().catchError((Object _) {
        debugPrint('No se pudo cerrar el canal de incidentes.');
      });
    }
  }

  Future<void> _switch() async {
    _cancel();
    final token = _generation;
    final user = widget.userId;
    final watch = widget.watch;
    if (user == null || watch == null) return;
    await _closing;
    if (!mounted || token != _generation) return;
    try {
      _stop = watch(user, (id) {
        if (mounted && token == _generation) _queue(id);
      });
    } catch (_) {
      debugPrint('No se pudo iniciar Realtime de incidentes.');
    }
  }

  // Empty set means reconcile the full view after a join or resume.
  void _queue(String? id) {
    if (id == null) {
      _resync = true;
    } else {
      _ids.add(id);
    }
    _batch ??= Timer(const Duration(milliseconds: 250), () {
      _batch = null;
      _signals.add(_resync ? const <String>{} : Set.unmodifiable(_ids));
      _ids.clear();
      _resync = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _stop != null) _queue(null);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancel();
    _signals.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _IncidentSignals(stream: _signals.stream, child: widget.child);
}

class _IncidentSignals extends InheritedWidget {
  const _IncidentSignals({required this.stream, required super.child});
  final Stream<Set<String>> stream;
  @override
  bool updateShouldNotify(_IncidentSignals oldWidget) =>
      stream != oldWidget.stream;
}

mixin LiveIncidents<T extends StatefulWidget> on State<T> {
  Stream<Set<String>>? _source;
  StreamSubscription<Set<String>>? _listener;
  void incidentsChanged(Set<String> ids);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = context
        .dependOnInheritedWidgetOfExactType<_IncidentSignals>()
        ?.stream;
    if (stream == _source) return;
    _listener?.cancel();
    _source = stream;
    _listener = stream?.listen(incidentsChanged);
  }

  @override
  void dispose() {
    _listener?.cancel();
    super.dispose();
  }
}

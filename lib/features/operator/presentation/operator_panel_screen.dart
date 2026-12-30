import 'package:flutter/material.dart';

import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/empty_state.dart';

class OperatorPanelScreen extends StatelessWidget {
  const OperatorPanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppScaffold(
      key: ValueKey('screen_operatorPanel'),
      title: 'Panel operador',
      children: [
        EmptyState(
          title: 'Panel no disponible',
          description: 'Puedes consultar los reportes desde Ver incidentes.',
        ),
      ],
    );
  }
}

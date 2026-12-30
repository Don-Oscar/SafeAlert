import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

import '../../domain/incident_record.dart';

/// Keeps private image bytes scoped to this viewer and account.
class PrivateIncidentPhoto extends StatefulWidget {
  const PrivateIncidentPhoto({
    super.key,
    required this.reader,
    required this.userId,
    required this.path,
    this.thumbnail = false,
  });

  final IncidentReader reader;
  final String userId;
  final String path;
  final bool thumbnail;

  @override
  State<PrivateIncidentPhoto> createState() => _PrivateIncidentPhotoState();
}

class _PrivateIncidentPhotoState extends State<PrivateIncidentPhoto> {
  late Future<Uint8List> _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PrivateIncidentPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.userId != oldWidget.userId ||
        widget.path != oldWidget.path ||
        widget.reader != oldWidget.reader) {
      _load();
    }
  }

  void _load() {
    _photo = widget.reader.loadPhoto(userId: widget.userId, path: widget.path);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.image),
      child: SizedBox(
        width: widget.thumbnail ? 72 : double.infinity,
        height: widget.thumbnail ? 72 : 240,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: FutureBuilder<Uint8List>(
            future: _photo,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: 'Cargando foto',
                    ),
                  ),
                );
              }
              if (snapshot.hasError || snapshot.data == null) {
                return _unavailable(context);
              }
              return Image.memory(
                snapshot.data!,
                key: ValueKey('photo_${widget.path}'),
                fit: widget.thumbnail ? BoxFit.cover : BoxFit.contain,
                cacheWidth: widget.thumbnail ? 180 : 1280,
                semanticLabel: widget.thumbnail
                    ? 'Miniatura del incidente'
                    : 'Fotografía del incidente',
                errorBuilder: (context, error, stackTrace) =>
                    _unavailable(context),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _unavailable(BuildContext context) {
    final retry = IconButton(
      tooltip: 'Reintentar foto',
      onPressed: () => setState(_load),
      icon: const Icon(Icons.refresh),
    );
    if (widget.thumbnail) return Center(child: retry);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Flexible(
            child: Text(
              'Foto no disponible',
              textAlign: TextAlign.start,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton.icon(
            onPressed: () => setState(_load),
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar foto'),
          ),
        ],
      ),
    );
  }
}

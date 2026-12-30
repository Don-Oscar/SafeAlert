import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/incident_report.dart';

// Se crea una imagen de píxeles nueva: el JPEG no hereda EXIF/GPS del original.
Uint8List prepareReportPhoto(Uint8List bytes) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    throw const ReportFailure(
      'No se pudo leer la foto. Prueba con una imagen JPEG o PNG.',
    );
  }
  if (decoded == null) {
    throw const ReportFailure(
      'No se pudo leer la foto. Prueba con una imagen JPEG o PNG.',
    );
  }
  decoded = img.bakeOrientation(decoded);
  if (decoded.width > 1600 || decoded.height > 1600) {
    decoded = img.copyResize(
      decoded,
      width: decoded.width >= decoded.height ? 1600 : null,
      height: decoded.height > decoded.width ? 1600 : null,
    );
  }
  final pixels = decoded.getBytes(order: img.ChannelOrder.rgb);
  final clean = img.Image.fromBytes(
    width: decoded.width,
    height: decoded.height,
    bytes: pixels.buffer,
    bytesOffset: pixels.offsetInBytes,
    numChannels: 3,
  );
  final result = img.encodeJpg(clean, quality: 85);
  if (result.length > 5 * 1024 * 1024) {
    throw const ReportFailure(
      'La foto supera 5 MB. Selecciona una imagen más pequeña.',
    );
  }
  return result;
}

class MobileIncidentServices implements IncidentServices {
  MobileIncidentServices({SupabaseClient? client, ImagePicker? picker})
    : _providedClient = client,
      _picker = picker ?? ImagePicker();
  final SupabaseClient? _providedClient;
  final ImagePicker _picker;
  SupabaseClient get _client => _providedClient ?? Supabase.instance.client;
  static const bucket = 'incident-images';

  @override
  Future<List<IncidentCategory>> loadCategories() async {
    final rows = await _client
        .from('categories')
        .select('id,name')
        .order('id')
        .timeout(const Duration(seconds: 15));
    return rows
        .map((row) => IncidentCategory(row['id'] as int, row['name'] as String))
        .toList();
  }

  Future<Uint8List> _readPhoto(XFile file) async {
    if (await file.length() > 32 * 1024 * 1024) {
      throw const ReportFailure('Selecciona una foto de menos de 32 MB.');
    }
    return compute(prepareReportPhoto, await file.readAsBytes());
  }

  @override
  Future<Uint8List?> pickPhoto({required bool camera}) async {
    try {
      final file = await _picker.pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
        requestFullMetadata: false,
      );
      return file == null ? null : await _readPhoto(file);
    } on PlatformException catch (error) {
      if (error.code.contains('denied') || error.code.contains('restricted')) {
        throw const ReportFailure(
          'No hay permiso para acceder a la cámara o las fotos. Puedes habilitarlo en Ajustes.',
        );
      }
      throw const ReportFailure(
        'No se pudo abrir la cámara o galería. Inténtalo nuevamente.',
      );
    }
  }

  @override
  Future<Uint8List?> recoverPhoto() async {
    if (!Platform.isAndroid) return null;
    final response = await _picker.retrieveLostData();
    if (response.exception != null) {
      throw const ReportFailure(
        'No se pudo recuperar la foto. Selecciónala nuevamente.',
      );
    }
    final files = response.files;
    return files == null || files.isEmpty ? null : _readPhoto(files.first);
  }

  @override
  Future<ReportLocation> locate() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ReportFailure(
        'Activa la ubicación del teléfono y vuelve a intentarlo.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const ReportFailure(
        'El permiso de ubicación está bloqueado. Habilítalo en Ajustes.',
      );
    }
    if (permission == LocationPermission.denied) {
      throw const ReportFailure(
        'Necesitamos permiso de ubicación para guardar la zona del incidente.',
      );
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 25),
        ),
      );
      return ReportLocation(position.latitude, position.longitude);
    } on TimeoutException {
      throw const ReportFailure(
        'No se obtuvo la ubicación a tiempo. Acércate a una zona con señal y reintenta.',
      );
    }
  }

  @override
  Future<void> openPermissions() async {
    await Geolocator.openAppSettings();
  }

  @override
  Future<String> publish(IncidentDraft draft) async {
    final client = _client;
    final owner = client.auth.currentUser?.id;
    if (owner == null) {
      throw const ReportFailure('Tu sesión terminó. Vuelve a iniciar sesión.');
    }
    // Primero comprueba si el servidor ya guardó este envío y si hay conexión.
    final previous = await client
        .from('incidents')
        .select('id')
        .eq('user_id', owner)
        .eq('client_request_id', draft.requestId)
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    if (previous != null) return previous['id'] as String;
    String? path;
    if (draft.photo != null) {
      path = '$owner/${draft.requestId}.jpg';
      final storage = client.storage.from(bucket);
      if (!await storage.exists(path).timeout(const Duration(seconds: 15))) {
        try {
          await storage
              .uploadBinary(
                path,
                draft.photo!,
                fileOptions: const FileOptions(
                  contentType: 'image/jpeg',
                  upsert: false,
                  cacheControl: '3600',
                ),
              )
              .timeout(const Duration(seconds: 45));
        } on StorageException catch (error) {
          if (error.statusCode != '409' && error.error != 'Duplicate') rethrow;
        }
      }
    }
    if (client.auth.currentUser?.id != owner) {
      throw const ReportFailure(
        'La cuenta cambió. Abre el formulario desde tu sesión actual.',
      );
    }
    final id = await client
        .rpc(
          'publish_incident',
          params: {
            'p_owner_id': owner,
            'p_request_id': draft.requestId,
            'p_category_id': draft.categoryId,
            'p_description': draft.description,
            'p_latitude': draft.location.latitude,
            'p_longitude': draft.location.longitude,
            'p_image_path': path,
          },
        )
        .timeout(const Duration(seconds: 30));
    return id as String;
  }
}

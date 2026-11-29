import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

/// Resultado de pedir acceso a la cámara antes de abrirla.
enum CameraAccess { granted, denied, permanentlyDenied, unsupported }

/// Encapsula cámara, galería y permisos para que la interfaz no dependa
/// de cada plataforma.
class DeviceMedia {
  DeviceMedia({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  /// La cámara solo se ofrece donde existe un plugin nativo que la abra.
  /// En web y escritorio se usa el selector de archivos como alternativa.
  bool get cameraAvailable =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android ||
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  String get galleryLabel =>
      cameraAvailable ? 'Elegir de la galería' : 'Elegir archivo de imagen';

  /// Solicita el permiso de cámara en tiempo de ejecución (Android 6+).
  Future<CameraAccess> requestCamera() async {
    if (!cameraAvailable) return CameraAccess.unsupported;
    final status = await Permission.camera.request();
    if (status.isGranted || status.isLimited) return CameraAccess.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return CameraAccess.permanentlyDenied;
    }
    return CameraAccess.denied;
  }

  Future<bool> openSettings() => openAppSettings();

  Future<XFile?> pick(ImageSource source) =>
      _picker.pickImage(source: source, imageQuality: 40, maxWidth: 850);
}

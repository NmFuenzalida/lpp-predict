import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../config/supabase_config.dart';

class CompressedImage {
  final Uint8List bytes;
  final int width;
  final int height;

  const CompressedImage({
    required this.bytes,
    required this.width,
    required this.height,
  });
}

class ImageCompressor {
  static Future<CompressedImage> compress(Uint8List imageBytes) async {
    final original = img.decodeImage(imageBytes);
    if (original == null) {
      throw ArgumentError('No se pudo decodificar la imagen');
    }
    // Aplicar la rotacion y borrar EXIF: puede traer GPS, fecha y equipo.
    final decoded = img.bakeOrientation(original)..exif = img.ExifData();

    final maxDim = SupabaseConfig.maxImageDimension;
    img.Image resized;
    if (decoded.width > maxDim || decoded.height > maxDim) {
      if (decoded.width >= decoded.height) {
        resized = img.copyResize(decoded, width: maxDim);
      } else {
        resized = img.copyResize(decoded, height: maxDim);
      }
    } else {
      resized = decoded;
    }

    var quality = SupabaseConfig.jpegQuality;
    var encoded = Uint8List.fromList(
      img.encodeJpg(resized, quality: quality),
    );

    // Si supera el limite, reducir calidad
    if (encoded.length > SupabaseConfig.maxFileSizeBytes && quality > 50) {
      encoded = Uint8List.fromList(
        img.encodeJpg(resized, quality: 60),
      );
    }

    return CompressedImage(
      bytes: encoded,
      width: resized.width,
      height: resized.height,
    );
  }
}

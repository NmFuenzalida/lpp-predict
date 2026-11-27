import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lpp_classifier/services/gemma_service.dart';
import 'package:lpp_classifier/services/image_compressor.dart';

void main() {
  test('la foto que se sube no lleva metadatos EXIF', () async {
    final foto = img.Image(width: 32, height: 16);
    foto.exif.imageIfd['Make'] = 'TelefonoDePrueba';
    final original = Uint8List.fromList(img.encodeJpg(foto));
    expect(img.decodeJpg(original)!.exif.isEmpty, isFalse);

    final salida = await ImageCompressor.compress(original);

    expect(img.decodeJpg(salida.bytes)!.exif.isEmpty, isTrue);
  });

  test('solo se aceptan categorias conocidas del LLM', () {
    expect(extraerCategoria('x [CATEGORIA: sin_lesion].'), 'sin_lesion');
    expect(extraerCategoria('[CATEGORIA: estadio_X]'), isNull);
    expect(extraerCategoria('sin marcador'), isNull);
  });
}

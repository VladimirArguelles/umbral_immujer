import 'package:flutter_test/flutter_test.dart';
import 'package:umbral_immujer/src/core/services/storage_url_service.dart';

void main() {
  group('StorageUrlService.extractStorageLocation', () {
    test('extrae bucket y ruta desde URL pública antigua de comprobantes', () {
      const legacyUrl =
          'https://kkgacvhbcxgoxjpnkxmw.supabase.co/storage/v1/object/public/comprobantes/comprobantes/survey_alumno_123.jpg';

      final loc = StorageUrlService.extractStorageLocation(legacyUrl);

      expect(loc.isExternalUrl, isFalse);
      expect(loc.bucket, 'comprobantes');
      expect(loc.path, 'comprobantes/survey_alumno_123.jpg');
    });

    test('extrae bucket y ruta desde URL pública antigua de justificativos', () {
      const legacyUrl =
          'https://kkgacvhbcxgoxjpnkxmw.supabase.co/storage/v1/object/public/justificativos/justificativos/justificativo_alumno_123.png';

      final loc = StorageUrlService.extractStorageLocation(legacyUrl);

      expect(loc.isExternalUrl, isFalse);
      expect(loc.bucket, 'justificativos');
      expect(loc.path, 'justificativos/justificativo_alumno_123.png');
    });

    test('re-extrae bucket y ruta desde URL firmada expirada (/sign/ + ?token=)', () {
      const signedUrl =
          'https://kkgacvhbcxgoxjpnkxmw.supabase.co/storage/v1/object/sign/comprobantes/comprobantes/survey_alumno_123.jpg?token=expired-jwt';

      final loc = StorageUrlService.extractStorageLocation(signedUrl);

      expect(loc.isExternalUrl, isFalse);
      expect(loc.bucket, 'comprobantes');
      expect(loc.path, 'comprobantes/survey_alumno_123.jpg');
    });

    test('preserva ruta relativa nueva de comprobantes y justificativos', () {
      final compLoc = StorageUrlService.extractStorageLocation(
        'comprobantes/survey_alumno_123.jpg',
      );
      expect(compLoc.isExternalUrl, isFalse);
      expect(compLoc.bucket, 'comprobantes');
      expect(compLoc.path, 'comprobantes/survey_alumno_123.jpg');

      final justLoc = StorageUrlService.extractStorageLocation(
        'justificativos/justificativo_alumno_123.jpg',
      );
      expect(justLoc.isExternalUrl, isFalse);
      expect(justLoc.bucket, 'justificativos');
      expect(justLoc.path, 'justificativos/justificativo_alumno_123.jpg');
    });

    test('normaliza prefijo duplicado de bucket si existiera', () {
      final loc = StorageUrlService.extractStorageLocation(
        'comprobantes/comprobantes/survey_alumno_123.jpg',
      );
      expect(loc.bucket, 'comprobantes');
      expect(loc.path, 'comprobantes/survey_alumno_123.jpg');
    });

    test('marca URLs externas ajenas a Storage como isExternalUrl', () {
      final loc = StorageUrlService.extractStorageLocation(
        'https://example.com/archivo.png',
      );
      expect(loc.isExternalUrl, isTrue);
    });
  });
}

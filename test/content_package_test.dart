import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/backend/content_package_service.dart';

void main() {
  test('compacta e restaura JSON sem perder dados', () {
    final service = ContentPackageService();
    final payload = <String, Object?>{
      'schemaVersion': 1,
      'examId': 'exam-1',
      'questions': List.generate(
        80,
        (index) => {
          'position': index + 1,
          'statement': 'Enunciado repetido para compactação eficiente.',
          'options': ['A', 'B', 'C', 'D', 'E'],
        },
      ),
    };

    final package = service.create(payload);
    final restored = service.open(package.bytes);
    expect(
      service.open(
        package.bytes,
        maxUncompressedBytes: package.uncompressedBytes,
      )['examId'],
      'exam-1',
    );
    expect(
      () => service.open(package.bytes, maxUncompressedBytes: 8),
      throwsFormatException,
    );

    expect(restored['examId'], 'exam-1');
    expect((restored['questions'] as List).length, 80);
    expect(package.bytes.length, lessThan(package.uncompressedBytes));
    expect(package.sha256, hasLength(64));
  });

  test('limita descompressão mesmo com tamanho gzip adulterado', () {
    final compressed = Uint8List.fromList(
      GZipEncoder().encode(List<int>.filled(256 * 1024, 0)),
    );
    // GZIP ISIZE is only a hint; never trust it as the actual output bound.
    compressed[compressed.length - 4] = 1;
    compressed[compressed.length - 3] = 0;
    compressed[compressed.length - 2] = 0;
    compressed[compressed.length - 1] = 0;

    expect(
      () =>
          ContentPackageService().open(compressed, maxUncompressedBytes: 1024),
      throwsFormatException,
    );
  });
}

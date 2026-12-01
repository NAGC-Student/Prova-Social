import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/widgets/profile_avatar.dart';

void main() {
  testWidgets('shows a person placeholder when the remote image fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProfileAvatar(radius: 24, image: _FailingImageProvider()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FailingImageProvider extends ImageProvider<Object> {
  const _FailingImageProvider();

  @override
  Future<Object> obtainKey(ImageConfiguration configuration) async => this;

  @override
  ImageStreamCompleter loadImage(Object key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        Future<ImageInfo>.error(StateError('Image unavailable')),
      );
}

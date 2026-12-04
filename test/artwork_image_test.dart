import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/widgets/artwork_image.dart';

void main() {
  test('thumbnails decode at display size, headers at full size', () {
    expect(thumbnailDecodeWidth(96, 2.625), 252);
    expect(thumbnailDecodeWidth(null, 3), isNull);
  });
}

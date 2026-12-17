import 'dart:convert';

import 'package:claude_code_as_model/claude_code_as_model.dart';
import 'package:test/test.dart';

void main() {
  const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  final png = [...pngSignature, 1, 2, 3];
  final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 9];
  final gif = [...ascii.encode('GIF89a'), 0];
  final webp = [...ascii.encode('RIFF'), 0, 0, 0, 0, ...ascii.encode('WEBP')];

  group('an image', () {
    test('takes its format from its bytes', () {
      expect([
        for (final bytes in [png, jpeg, gif, webp])
          ToolResultImage.fromBytes(bytes)?.format,
      ], ToolResultImageFormat.values);
    });

    test('is none when its bytes start with no known signature, or are '
        'not bytes', () {
      expect(ToolResultImage.fromBytes(ascii.encode('hello')), isNull);
      expect(ToolResultImage.fromBytes(const []), isNull);
      expect(ToolResultImage.fromBytes(pngSignature.sublist(0, 7)), isNull);
      expect(ToolResultImage.fromBytes([...png, 256]), isNull);
    });

    test('read from base64 only when it is canonical, and an image', () {
      final text = base64.encode(png);
      expect(ToolResultImage.fromBase64(text)?.bytes, png);
      expect(ToolResultImage.fromBase64(text.replaceAll('=', '')), isNull);
      expect(ToolResultImage.fromBase64('not base64!'), isNull);
      expect(ToolResultImage.fromBase64(base64.encode([1, 2, 3])), isNull);
    });

    test('keeps the bytes it was made from, whatever happens to them', () {
      final bytes = [...png];
      final image = ToolResultImage.fromBytes(bytes)!;
      bytes[0] = 0;
      expect(image.bytes, png);
      expect(image.format, ToolResultImageFormat.png);
    });
  });

  group('a tool result', () {
    final id = ToolCallId.parse('toolu_1')!;
    final a = ToolResultImage.fromBytes(png)!;
    final b = ToolResultImage.fromBytes(jpeg)!;

    test('writes its images after its text, in order', () {
      final message = UserMessage([
        ToolResultBlock(toolUseId: id, text: 'two frames', images: [a, b]),
      ]);
      expect(message.content, [
        {
          'type': 'tool_result',
          'tool_use_id': 'toolu_1',
          'content': [
            {'type': 'text', 'text': 'two frames'},
            for (final (image, type) in [(a, 'image/png'), (b, 'image/jpeg')])
              {
                'type': 'image',
                'source': {
                  'type': 'base64',
                  'media_type': type,
                  'data': image.base64Text,
                },
              },
          ],
        },
      ]);
    });

    test('is equal only with the same images in the same order', () {
      ToolResultBlock made(List<ToolResultImage> images) =>
          ToolResultBlock(toolUseId: id, text: 't', images: images);
      expect(made([a, b]), made([a, b]));
      expect(made([a, b]).hashCode, made([a, b]).hashCode);
      expect(made([a, b]), isNot(made([b, a])));
      expect(made([a]), isNot(made([])));
    });

    test('cannot change once made', () {
      final images = [a];
      final block = ToolResultBlock(toolUseId: id, text: 't', images: images);
      images.add(b);
      expect(block.images, [a]);
      expect(() => block.images.add(b), throwsUnsupportedError);
    });
  });
}

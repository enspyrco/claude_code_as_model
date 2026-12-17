import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// `make_frames <dir>`: writes `frame1.png` (a red circle on blue) and
/// `frame2.png` (a yellow triangle on green), 960x540 with light noise, the
/// size of a screenshot lg-tv's game tool sends.
void main(List<String> args) {
  final [out] = args;
  final random = Random(7);
  const width = 960, height = 540;

  Uint8List frame(
    List<int> background,
    List<int> shape,
    bool Function(int x, int y) inside,
  ) {
    final rows = BytesBuilder(copy: false);
    for (var y = 0; y < height; y++) {
      rows.addByte(0);
      for (var x = 0; x < width; x++) {
        for (final c in inside(x, y) ? shape : background) {
          rows.addByte((c + random.nextInt(7) - 3).clamp(0, 255));
        }
      }
    }
    return rows.takeBytes();
  }

  void png(String path, Uint8List rows) {
    final file = BytesBuilder(copy: false)
      ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    void chunk(String kind, List<int> data) {
      final body = [...kind.codeUnits, ...data];
      file
        ..add(_uint32(data.length))
        ..add(body)
        ..add(_uint32(_crc32(body)));
    }

    chunk('IHDR', [..._uint32(width), ..._uint32(height), 8, 2, 0, 0, 0]);
    chunk('IDAT', ZLibCodec(level: 9).encode(rows));
    chunk('IEND', const []);
    File(path).writeAsBytesSync(file.takeBytes());
  }

  png(
    '$out/frame1.png',
    frame([20, 40, 200], [220, 20, 20], (x, y) {
      final dx = x - 480, dy = y - 270;
      return dx * dx + dy * dy < 200 * 200;
    }),
  );
  png(
    '$out/frame2.png',
    frame(
      [20, 160, 40],
      [240, 220, 20],
      (x, y) => y > 120 && y < 460 && (x - 480).abs() < (y - 120) * 0.7,
    ),
  );
}

List<int> _uint32(int n) => [
  n >> 24 & 255,
  n >> 16 & 255,
  n >> 8 & 255,
  n & 255,
];

/// The CRC-32 a PNG chunk ends with.
int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final b in bytes) {
    crc ^= b;
    for (var k = 0; k < 8; k++) {
      crc = crc & 1 != 0 ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

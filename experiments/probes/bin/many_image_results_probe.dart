import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:claude_code_as_model/claude_code_as_model.dart';

/// Arguments: CLAUDE WORK_FOLDER COUNT WIDTH HEIGHT [OVERSIZED]. The probe
/// asks through this package with `count - 1` planted screenshot calls whose
/// results each carry one frame, and a question that is the last call's
/// result carrying the last frame. Frame i is a flat background of the
/// colour `_colours[i % 7]` with a white disc, so the answer can be checked.
/// The first `oversized` frames (none by default) are 3840x2160 instead.
/// Claude Code's stdout is copied to `PROBE_RAW_OUTPUT` when it is set.
/// Prints how the run ended and the frames' sizes. The token is a fake
/// unless `PROBE_TOKEN` is set.
Future<void> main(List<String> args) async {
  final [claude, work, countText, widthText, heightText, ...rest] = args;
  final count = int.parse(countText);
  final oversized = rest.isEmpty ? 0 : int.parse(rest.single);
  final width = int.parse(widthText), height = int.parse(heightText);
  final frames = [
    for (var i = 0; i < count; i++)
      ToolResultImage.fromBytes(
        i < oversized
            ? _frame(3840, 2160, _colours[i % 7].$2)
            : _frame(width, height, _colours[i % 7].$2),
      )!,
  ];
  final screenshot = OfferedTool(
    name: ToolName.of('screenshot'),
    description: 'Capture the screen.',
    inputSchema: JsonObject.of({'type': 'object', 'properties': {}}),
  );
  ToolCallId id(int i) => ToolCallId.parse('toolu_${i + 1}')!;
  ToolUseBlock call(int i) =>
      ToolUseBlock(id: id(i), name: screenshot.name, input: JsonObject.of({}));
  final ended = await runConversation(
    ClaudeCodeSetup(
      credential: ClaudeCodeSetupToken.parse(
        Platform.environment['PROBE_TOKEN'] ?? 'sk-ant-oat01-${'a' * 95}',
      )!,
      model: ClaudeModel.parse('claude-haiku-5-5')!,
      systemPrompt:
          'You take screenshots until the user has $count, then name the '
          'background colour of the first and the last, in one line.',
      tools: [screenshot],
    ),
    ClaudeCodeLauncher(
      workingFolder: Directory(work),
      executable: claude,
      log: stderr.writeln,
    ),
    planted: [
      UserMessage.text('Take $count screenshots, one at a time.'),
      AssistantMessage([call(0)]),
      for (var i = 0; i < count - 1; i++) ...[
        UserMessage([
          ToolResultBlock(
            toolUseId: id(i),
            text: 'Frame ${i + 1}.',
            images: [frames[i]],
          ),
        ]),
        AssistantMessage([call(i + 1)]),
      ],
    ],
    question: UserMessage([
      ToolResultBlock(
        toolUseId: id(count - 1),
        text: 'Frame $count.',
        images: [frames.last],
      ),
    ]),
    deadline: const Duration(minutes: 4),
    rawOutput: switch (Platform.environment['PROBE_RAW_OUTPUT']) {
      final path? => File(path),
      null => null,
    },
  );
  stdout
    ..writeln(switch (ended.result) {
      Answered(:final text) => 'answered: $text',
      ApiFailed(:final category, :final cause, :final status, :final why) =>
        'api failed: $category $cause $status $why',
      Failed(:final reason, :final why) => 'failed: $reason $why',
      ToolsProposed() => 'tools proposed',
      Refused() => 'refused',
      DeadlineHit(:final deadline) => 'deadline hit: $deadline',
    })
    ..writeln(
      'expected first ${_colours[0].$1}, last ${_colours[(count - 1) % 7].$1}; '
      '$count frames of ${width}x$height, the first $oversized 3840x2160, '
      '${frames.map((f) => f.base64Text.length).reduce((a, b) => a + b)} '
      'base64 characters in all',
    );
}

const _colours = [
  ('red', [210, 30, 30]),
  ('green', [30, 170, 50]),
  ('blue', [30, 50, 210]),
  ('yellow', [235, 215, 30]),
  ('purple', [130, 40, 170]),
  ('orange', [240, 130, 20]),
  ('pink', [240, 120, 190]),
];

/// A PNG of [background] with a white disc in the middle and a sparse
/// sprinkle of noise, so it compresses well but is not a single colour.
Uint8List _frame(int width, int height, List<int> background) {
  final random = Random(width * height + background[0]);
  final rows = BytesBuilder(copy: false);
  final cx = width ~/ 2, cy = height ~/ 2, r = height ~/ 5;
  for (var y = 0; y < height; y++) {
    rows.addByte(0);
    for (var x = 0; x < width; x++) {
      final dx = x - cx, dy = y - cy;
      final pixel = dx * dx + dy * dy < r * r
          ? const [245, 245, 245]
          : background;
      final speck = random.nextInt(50) == 0 ? random.nextInt(31) - 15 : 0;
      for (final c in pixel) {
        rows.addByte((c + speck).clamp(0, 255));
      }
    }
  }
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
  chunk('IDAT', ZLibCodec(level: 6).encode(rows.takeBytes()));
  chunk('IEND', const []);
  return file.takeBytes();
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

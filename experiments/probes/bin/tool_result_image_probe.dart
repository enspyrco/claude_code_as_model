import 'dart:convert';
import 'dart:io';

import 'package:checked_json/checked_json.dart';
import 'package:claude_code_as_model/claude_code_as_model.dart';

/// `tool_result_image_probe <claude> <work folder> <earlier.png> <last.png>`:
/// asks through this package with a planted tool call whose result carries
/// `<earlier.png>`, and a question that is a second call's result carrying
/// `<last.png>`, so where each image arrives in the model request can be
/// compared with its bytes. Prints how the run ended and each image's
/// base64 length. The token is a fake unless `PROBE_TOKEN` is set.
Future<void> main(List<String> args) async {
  final [claude, work, earlierPath, lastPath] = args;
  ToolResultImage image(String path) =>
      ToolResultImage.fromBytes(File(path).readAsBytesSync())!;
  final earlier = image(earlierPath);
  final last = image(lastPath);
  final screenshot = OfferedTool(
    name: ToolName.of('screenshot'),
    description: 'Capture the screen.',
    inputSchema: JsonObject.of({'type': 'object', 'properties': {}}),
  );
  ToolUseBlock call(String id) => ToolUseBlock(
    id: ToolCallId.parse(id)!,
    name: screenshot.name,
    input: JsonObject.of({}),
  );
  final ended = await runConversation(
    ClaudeCodeSetup(
      credential: ClaudeCodeSetupToken.parse(
        Platform.environment['PROBE_TOKEN'] ?? 'sk-ant-oat01-${'a' * 95}',
      )!,
      model: ClaudeModel.parse('claude-haiku-5-5')!,
      systemPrompt: 'You look at screenshots and say exactly what you see.',
      tools: [screenshot],
    ),
    ClaudeCodeLauncher(
      workingFolder: Directory(work),
      executable: claude,
      log: stderr.writeln,
    ),
    planted: [
      UserMessage.text('Take a screenshot.'),
      AssistantMessage([call('toolu_01')]),
      UserMessage([
        ToolResultBlock(
          toolUseId: ToolCallId.parse('toolu_01')!,
          text: 'Frame 1.',
          images: [earlier],
        ),
      ]),
      AssistantMessage([TextBlock('Taking another.'), call('toolu_02')]),
    ],
    question: UserMessage([
      ToolResultBlock(
        toolUseId: ToolCallId.parse('toolu_02')!,
        text:
            'Frame 2. In one line each: what shape and colours is frame 1, '
            'and frame 2?',
        images: [last],
      ),
    ]),
    deadline: const Duration(minutes: 2),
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
      jsonEncode({
        'earlier': earlier.base64Text.length,
        'last': last.base64Text.length,
      }),
    );
}

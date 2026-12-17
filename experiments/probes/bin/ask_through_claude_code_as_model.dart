import 'dart:io';

import 'package:checked_json/checked_json.dart';
import 'package:claude_code_as_model/claude_code_as_model.dart';

/// `ask_through_claude_code_as_model <claude> <work folder>`: asks this
/// package the question `sdk_reference_recording`'s SDK script asks, with
/// the same system prompt, model and `read_note` tool, starting `<claude>`
/// (the recording one, through a script that sets its variables). Prints
/// how the run ended. The token is a fake: the recorder swaps it for the
/// stand-in API's key. `PROBE_SYSTEM_PROMPT_FILE` names a file whose text
/// replaces the system prompt.
Future<void> main(List<String> args) async {
  final ended = await runConversation(
    ClaudeCodeSetup(
      credential: ClaudeCodeSetupToken.parse('x' * 108)!,
      model: ClaudeModel.parse('claude-haiku-5-5')!,
      systemPrompt: switch (Platform.environment['PROBE_SYSTEM_PROMPT_FILE']) {
        final String path => File(path).readAsStringSync(),
        null => 'You are an agent. Use the tools. Never guess.',
      },
      tools: [
        OfferedTool(
          name: ToolName.of('read_note'),
          description: 'Read the note with this name.',
          inputSchema: JsonObject.of({
            'type': 'object',
            'properties': {
              'name': {'type': 'string'},
            },
            'required': ['name'],
          }),
        ),
      ],
    ),
    ClaudeCodeLauncher(
      workingFolder: Directory(args[1]),
      executable: args[0],
      log: stderr.writeln,
    ),
    planted: const [],
    question: UserMessage.text('Read note A and tell me what it says.'),
    deadline: const Duration(minutes: 2),
  );
  stdout.writeln(ended.result);
}

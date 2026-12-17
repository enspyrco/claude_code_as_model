/// The installed Claude Code's lists of API error categories and causes,
/// against [ApiErrorCategory] and [ApiErrorCause]. A new Claude Code can add
/// values; this names any the package does not know, so each is given a kind
/// before a host runs that version. Run it for every Claude Code a host is
/// given, like the contract test. `CLAUDE_CODE_CONTRACT_CLAUDE` is the
/// command, `claude` by default; skipped when it does not run or is not
/// supported.
///
/// A binary that holds its JavaScript as source has both lists in it. From
/// 2.1.345 the JavaScript is compiled, and its strings no longer sit in
/// lists, so the categories are read from the Agent SDK release built with
/// that Claude Code (its `claudeCodeVersion`), whose `sdk.d.ts` types the
/// same field; that needs `npm` and the network. The causes are published
/// nowhere else, so a compiled Claude Code's causes go unchecked.
@Tags(['claude'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:claude_code_as_model/claude_code_as_model.dart';
import 'package:test/test.dart';

void main() {
  final command =
      Platform.environment['CLAUDE_CODE_CONTRACT_CLAUDE'] ?? 'claude';
  final version = Process.runSync('sh', ['-c', '$command --version']);
  final number = ClaudeCodeVersion.parse('${version.stdout}');
  final binary = _binaryOf(command);
  if (number == null || !number.supported || binary == null) {
    test(
      'Claude Code\'s API error lists are the package\'s',
      () {},
      skip: '`$command` names no Claude Code binary the package knows',
    );
    return;
  }
  // Latin-1, so any byte decodes: the lists are ASCII inside machine code.
  final text = latin1.decode(binary.readAsBytesSync());
  final compiled = !text.contains(_sourceMark);
  final categories = ApiErrorCategory.values.map((c) => c.wire).nonNulls;

  test('its error categories are the package\'s', () async {
    if (!compiled) {
      final lists = _lists(text, _categoryList);
      expect(lists, hasLength(1), reason: 'one category list in $binary');
      _expectKnown(lists.single, categories.toSet());
      return;
    }
    final types = await _sdkTypesFor(number);
    if (types == null) {
      markTestSkipped(
        '$number is compiled, and no Agent SDK release built with it '
        'could be fetched with npm',
      );
      return;
    }
    final lists = _lists(types, _categoryType);
    expect(
      lists,
      hasLength(1),
      reason: 'one SDKAssistantMessageError in the SDK for $number',
    );
    _expectKnown(lists.single, categories.toSet());
  });

  test('its error causes, when it has them, are the package\'s', () {
    if (compiled) {
      markTestSkipped('$number is compiled, so its causes cannot be read');
      return;
    }
    final lists = _lists(text, _causeList);
    if (lists.isEmpty) {
      markTestSkipped('$number sends no api_error');
      return;
    }
    expect(lists, hasLength(1), reason: 'one api_error list in $binary');
    _expectKnown(lists.single, {for (final c in ApiErrorCause.values) c.wire});
  });
}

/// In the category list of a binary that holds its JavaScript as source,
/// and nowhere in a compiled one, which keeps each string once and bare.
const _sourceMark = '"authentication_failed"';

/// The Agent SDK's type for an assistant message's `error`.
final _categoryType = RegExp(
  r"type SDKAssistantMessageError =((?:\s*\|?\s*'[a-z0-9_]+')+);",
);

/// The `sdk.d.ts` of the Agent SDK release whose `claudeCodeVersion` is
/// [version], fetched with npm; null when npm, the network or such a
/// release is missing. A release's patch number has been its Claude Code's.
Future<String?> _sdkTypesFor(ClaudeCodeVersion version) async {
  const sdk = '@anthropic-ai/claude-agent-sdk';
  final dir = await Directory.systemTemp.createTemp('agent_sdk_types');
  try {
    final listed = await _npm(['view', sdk, 'versions', '--json'], dir);
    if (listed == null) return null;
    final candidates = switch (jsonDecode(listed)) {
      final List<Object?> all => [
        for (final v in all.whereType<String>())
          if (v.endsWith('.${version.patch}')) v,
      ],
      _ => const <String>[],
    };
    for (final candidate in candidates) {
      final built = await _npm([
        'view',
        '$sdk@$candidate',
        'claudeCodeVersion',
      ], dir);
      if (built?.trim() != '$version') continue;
      final packed = await _npm(['pack', '-q', '$sdk@$candidate'], dir);
      if (packed == null) return null;
      final tar = await Process.run('tar', [
        'xzf',
        packed.trim(),
        'package/sdk.d.ts',
      ], workingDirectory: dir.path);
      if (tar.exitCode != 0) return null;
      return await File('${dir.path}/package/sdk.d.ts').readAsString();
    }
    return null;
  } finally {
    await dir.delete(recursive: true);
  }
}

/// What `npm [arguments]` prints, run in [dir]; null when it fails or there
/// is no npm.
Future<String?> _npm(List<String> arguments, Directory dir) async {
  try {
    final r = await Process.run('npm', arguments, workingDirectory: dir.path);
    return r.exitCode == 0 ? '${r.stdout}' : null;
  } on ProcessException {
    return null;
  }
}

/// Claude Code's schema for `error`, under a name minified per version.
final _categoryList = RegExp(
  r'\(\[("authentication_failed","oauth_org_not_allowed","account_on_hold"'
  r'(?:,"[a-z0-9_]+")*)\]',
);

/// Claude Code's schema for `api_error`, under a name minified per version.
final _causeList = RegExp(r'api_error:[\w$]+\(\[((?:"[a-z0-9_]+",?)+)\]\)');

/// Each distinct list [pattern] finds in [text], as its values, quoted
/// either way.
Set<Set<String>> _lists(String text, RegExp pattern) {
  final found = <String>{
    for (final match in pattern.allMatches(text)) match.group(1)!,
  };
  return {
    for (final list in found)
      {
        for (final m in RegExp(r"""["']([a-z0-9_]+)["']""").allMatches(list))
          m.group(1)!,
      },
  };
}

/// Every value [claudeCode] can send is one the package knows. The package
/// may know more: an older Claude Code never sends what was added later.
void _expectKnown(Set<String> claudeCode, Set<String> package) {
  expect(
    claudeCode.difference(package),
    isEmpty,
    reason: 'values Claude Code can send that the package does not know',
  );
}

/// The file [command] runs, links followed; null when it is not found or is
/// too small to be Claude Code's binary, such as a wrapper script.
File? _binaryOf(String command) {
  final found = Process.runSync('sh', ['-c', 'command -v $command']);
  final path = '${found.stdout}'.trim();
  if (found.exitCode != 0 || path.isEmpty) return null;
  final file = File(File(path).resolveSymbolicLinksSync());
  return file.lengthSync() > 1 << 20 ? file : null;
}

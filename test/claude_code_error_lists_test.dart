/// The installed Claude Code's lists of API error categories and causes,
/// read from its binary, against [ApiErrorCategory] and [ApiErrorCause].
/// A new Claude Code can add values; this names any the package does not
/// know, so each is given a kind before a host runs that version. Run it for every Claude Code a host
/// is given, like the contract test. `CLAUDE_CODE_CONTRACT_CLAUDE` is the
/// command, `claude` by default; skipped when it does not run, is not
/// supported, or is not a binary that holds the lists.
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

  test('its error categories are the package\'s', () {
    final lists = _lists(text, _categoryList);
    expect(lists, hasLength(1), reason: 'one category list in $binary');
    _expectKnown(lists.single, {
      for (final c in ApiErrorCategory.values) ?c.wire,
    });
  });

  test('its error causes, when it has them, are the package\'s', () {
    final lists = _lists(text, _causeList);
    if (lists.isEmpty) {
      markTestSkipped('$number sends no api_error');
      return;
    }
    expect(lists, hasLength(1), reason: 'one api_error list in $binary');
    _expectKnown(lists.single, {for (final c in ApiErrorCause.values) c.wire});
  });
}

/// Claude Code's schema for `error`, under a name minified per version.
final _categoryList = RegExp(
  r'\(\[("authentication_failed","oauth_org_not_allowed","account_on_hold"'
  r'(?:,"[a-z0-9_]+")*)\]',
);

/// Claude Code's schema for `api_error`, under a name minified per version.
final _causeList = RegExp(r'api_error:[\w$]+\(\[((?:"[a-z0-9_]+",?)+)\]\)');

/// Each distinct list [pattern] finds in [text], as its values.
Set<Set<String>> _lists(String text, RegExp pattern) {
  final found = <String>{
    for (final match in pattern.allMatches(text)) match.group(1)!,
  };
  return {
    for (final list in found)
      {for (final m in RegExp('"([a-z0-9_]+)"').allMatches(list)) m.group(1)!},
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

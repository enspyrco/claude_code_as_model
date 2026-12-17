import 'dart:convert';

import 'package:checked_json/checked_json.dart';

/// The name of the MCP server through which the caller's tools are offered.
/// The model sees each tool as `mcp__tools__<name>`.
const toolServer = 'tools';

/// What Claude Code puts before an offered tool's name.
const offeredPrefix = 'mcp__${toolServer}__';

/// The longest name a tool can be offered under: the Messages API takes
/// 64 characters, [offeredPrefix] included.
const longestToolName = 64 - offeredPrefix.length;

/// The name a tool is offered under: 1 to [longestToolName] of `a-z`,
/// `A-Z`, `0-9`, `_` and `-`, so that with [offeredPrefix] it keeps the
/// Messages API's rule.
final class ToolName {
  const ToolName._(this.value);

  /// [name], written in code, as a tool name; one that breaks the rule is
  /// an [ArgumentError] naming it.
  factory ToolName.of(String name) =>
      parse(name) ??
      (throw ArgumentError.value(
        name,
        'name',
        'not 1 to $longestToolName of a-zA-Z0-9_-',
      ));

  /// [raw] as a tool name, or null when it breaks the rule.
  static ToolName? parse(String raw) =>
      _rule.hasMatch(raw) ? ToolName._(raw) : null;

  /// The tool [offered] names, as the model calls it, or null when it is
  /// not the name of a tool offered through [toolServer].
  static ToolName? parseOffered(String offered) =>
      offered.startsWith(offeredPrefix)
      ? parse(offered.substring(offeredPrefix.length))
      : null;

  static final _rule = RegExp('^[a-zA-Z0-9_-]{1,$longestToolName}\$');

  final String value;

  /// The name as the model is offered it and calls it.
  String get offered => '$offeredPrefix$value';

  @override
  bool operator ==(Object other) => other is ToolName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// A tool as the model is shown it: its [name], what it is for, and the
/// JSON Schema its input must match.
final class OfferedTool {
  const OfferedTool({
    required this.name,
    required this.description,
    required this.inputSchema,
  });

  final ToolName name;
  final String description;
  final JsonObject inputSchema;

  /// The tool as the package's MCP server lists it.
  JsonObject toJson() => JsonObject.of({
    'name': name.value,
    'description': description,
    'inputSchema': inputSchema.asUncheckedMap(),
  });

  @override
  bool operator ==(Object other) =>
      other is OfferedTool &&
      other.name == name &&
      other.description == description &&
      other.inputSchema == inputSchema;

  @override
  int get hashCode => Object.hash(name, description, inputSchema);
}

/// The id the model gives one tool call (`toolu_…`), echoed back with its
/// result and compared byte for byte. Loose on purpose, since it is only
/// ever echoed: 1 to 1,024 characters with no control characters.
final class ToolCallId {
  const ToolCallId._(this.value);

  /// [raw] as a call id, or null when it is empty, too long, or carries a
  /// control character.
  static ToolCallId? parse(String raw) =>
      raw.isNotEmpty && raw.length <= 1024 && !raw.contains(_control)
      ? ToolCallId._(raw)
      : null;

  static final _control = RegExp(r'[\x00-\x1f\x7f]');

  final String value;

  @override
  bool operator ==(Object other) => other is ToolCallId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// A block a user message can hold.
sealed class UserBlock {
  Object? get _wire;
}

/// A block an assistant message can hold.
sealed class AssistantBlock {
  Object? get _wire;
}

/// Text, from either side.
final class TextBlock implements UserBlock, AssistantBlock {
  const TextBlock(this.text);

  final String text;

  @override
  Object? get _wire => {'type': 'text', 'text': text};

  @override
  bool operator ==(Object other) => other is TextBlock && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// A call the model made to an offered tool, as a real `tool_use` block, so
/// no text can pass for one.
final class ToolUseBlock implements AssistantBlock {
  const ToolUseBlock({
    required this.id,
    required this.name,
    required this.input,
  });

  final ToolCallId id;
  final ToolName name;
  final JsonObject input;

  @override
  Object? get _wire => {
    'type': 'tool_use',
    'id': id.value,
    'name': name.offered,
    'input': input.asUncheckedMap(),
  };

  @override
  bool operator ==(Object other) =>
      other is ToolUseBlock &&
      other.id == id &&
      other.name == name &&
      other.input == input;

  @override
  int get hashCode => Object.hash(id, name, input);
}

/// The result of the call [toolUseId], as a real `tool_result` block.
final class ToolResultBlock implements UserBlock {
  /// [images] is copied, so the block cannot change after it is made.
  ToolResultBlock({
    required this.toolUseId,
    required this.text,
    List<ToolResultImage> images = const [],
    this.isError = false,
  }) : images = List.unmodifiable(images);

  final ToolCallId toolUseId;
  final String text;

  /// Images the tool answered with, such as a screenshot, written after
  /// [text] in this order.
  final List<ToolResultImage> images;
  final bool isError;

  @override
  Object? get _wire => {
    'type': 'tool_result',
    'tool_use_id': toolUseId.value,
    'content': [
      {'type': 'text', 'text': text},
      for (final image in images) image._wire,
    ],
    if (isError) 'is_error': true,
  };

  @override
  bool operator ==(Object other) =>
      other is ToolResultBlock &&
      other.toolUseId == toolUseId &&
      other.text == text &&
      _sameImages(other.images, images) &&
      other.isError == isError;

  @override
  int get hashCode =>
      Object.hash(toolUseId, text, Object.hashAll(images), isError);

  static bool _sameImages(List<ToolResultImage> a, List<ToolResultImage> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// An image format a tool result may carry, read from the image's own
/// first bytes.
enum ToolResultImageFormat {
  png('image/png'),
  jpeg('image/jpeg'),
  gif('image/gif'),
  webp('image/webp');

  const ToolResultImageFormat(this.mediaType);

  /// The format's media type, as the Messages API spells it.
  final String mediaType;

  /// The format [bytes] start with, or null when they start with none of
  /// these.
  static ToolResultImageFormat? of(List<int> bytes) {
    bool startsWith(List<int> signature, [int at = 0]) {
      if (bytes.length < at + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[at + i] != signature[i]) return false;
      }
      return true;
    }

    if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return png;
    }
    if (startsWith(const [0xFF, 0xD8, 0xFF])) return jpeg;
    if (startsWith(ascii.encode('GIF87a')) ||
        startsWith(ascii.encode('GIF89a'))) {
      return gif;
    }
    if (startsWith(ascii.encode('RIFF')) &&
        startsWith(ascii.encode('WEBP'), 8)) {
      return webp;
    }
    return null;
  }
}

/// An image a tool answered with, such as a screenshot.
///
/// Its [format] is read from its bytes, never told, so it is always one of
/// the [ToolResultImageFormat]s and says truly which. It holds the image as
/// its canonical base64, the form it takes on the wire.
final class ToolResultImage {
  const ToolResultImage._(this.base64Text, this.format);

  /// [bytes] as an image, or null unless every value is a byte (0 to 255)
  /// and they start with the signature of one of the
  /// [ToolResultImageFormat]s. Only the signature is checked, not that the
  /// rest decodes.
  static ToolResultImage? fromBytes(List<int> bytes) {
    // Read once, so the signature checked is the one stored.
    final snapshot = List<int>.of(bytes, growable: false);
    if (snapshot.any((b) => b < 0 || b > 255)) return null;
    if (ToolResultImageFormat.of(snapshot) case final format?) {
      return ToolResultImage._(base64.encode(snapshot), format);
    }
    return null;
  }

  /// [text] as base64 of an image, or null when it is not canonical base64
  /// (padded, standard alphabet, as [base64Text] is written) or not an
  /// image.
  static ToolResultImage? fromBase64(String text) {
    final List<int> bytes;
    try {
      bytes = base64.decode(text);
    } on FormatException {
      return null;
    }
    // One image has one spelling, so a replay matches byte for byte.
    if (base64.encode(bytes) != text) return null;
    if (ToolResultImageFormat.of(bytes) case final format?) {
      return ToolResultImage._(text, format);
    }
    return null;
  }

  /// The image as padded standard base64.
  final String base64Text;

  final ToolResultImageFormat format;

  /// The image's bytes, decoded afresh on each read.
  List<int> get bytes => base64.decode(base64Text);

  Object? get _wire => {
    'type': 'image',
    'source': {
      'type': 'base64',
      'media_type': format.mediaType,
      'data': base64Text,
    },
  };

  @override
  bool operator ==(Object other) =>
      other is ToolResultImage && other.base64Text == base64Text;

  @override
  int get hashCode => base64Text.hashCode;

  @override
  String toString() =>
      'ToolResultImage(${format.mediaType}, ${base64Text.length} base64 chars)';
}

/// Who says a message to Claude Code.
enum MessageRole { user, assistant }

/// One message as Claude Code's stdin carries it: who says it, and its
/// blocks. Equal when its side and blocks are.
sealed class ClaudeMessage {
  const ClaudeMessage();

  MessageRole get role;

  /// Its blocks as the Messages API spells them.
  List<Object?> get content;
}

/// What the person, or the tools' results, say.
final class UserMessage extends ClaudeMessage {
  /// [blocks], at least one; none is an [ArgumentError].
  UserMessage(List<UserBlock> blocks) : blocks = _blocks(blocks);

  /// One block of [text].
  UserMessage.text(String text) : blocks = List.unmodifiable([TextBlock(text)]);

  final List<UserBlock> blocks;

  @override
  MessageRole get role => MessageRole.user;

  @override
  List<Object?> get content => [for (final block in blocks) block._wire];

  @override
  bool operator ==(Object other) =>
      other is UserMessage && _sameBlocks(other.blocks, blocks);

  @override
  int get hashCode => Object.hash(role, Object.hashAll(blocks));
}

/// What the model said, or is planted as having said.
final class AssistantMessage extends ClaudeMessage {
  /// [blocks], at least one; none is an [ArgumentError].
  AssistantMessage(List<AssistantBlock> blocks) : blocks = _blocks(blocks);

  /// One block of [text].
  AssistantMessage.text(String text)
    : blocks = List.unmodifiable([TextBlock(text)]);

  final List<AssistantBlock> blocks;

  @override
  MessageRole get role => MessageRole.assistant;

  @override
  List<Object?> get content => [for (final block in blocks) block._wire];

  @override
  bool operator ==(Object other) =>
      other is AssistantMessage && _sameBlocks(other.blocks, blocks);

  @override
  int get hashCode => Object.hash(role, Object.hashAll(blocks));
}

List<B> _blocks<B>(List<B> blocks) => blocks.isEmpty
    ? throw ArgumentError.value(blocks, 'blocks', 'no blocks')
    : List.unmodifiable(blocks);

bool _sameBlocks(List<Object> a, List<Object> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The one line written to Claude Code's stdin for [message], the [index]th
/// of its conversation. A user message that is not [last] is only appended:
/// `shouldQuery: false` asks no model turn of it, and Claude Code
/// acknowledges it with a result that used no model. An assistant message
/// is appended at once and acknowledged by nothing. [last] is the message
/// the model answers.
///
/// An assistant message carries an id of its own, from its place in the
/// conversation: Claude Code joins assistant messages that share an id.
String stdinLine(
  ClaudeMessage message, {
  required int index,
  required bool last,
}) =>
    '${jsonEncode({
      'type': message.role.name,
      if (message.role == MessageRole.user && !last) 'shouldQuery': false,
      'message': {if (message.role == MessageRole.assistant) 'id': 'msg_turn_$index', 'role': message.role.name, 'content': message.content},
    })}\n';

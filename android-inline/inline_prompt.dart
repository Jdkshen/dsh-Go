// SPDX-License-Identifier: AGPL-3.0-only
// Local Android edition, 2026-12-29. Suggestions never enter the draft until accepted.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'mention/mention_controller.dart';

// l10n:keep Chinese shortcuts and prompt data, matching the local Pocket Tools library.
const _templates = [
  ('修复', 'xf', '请检查问题原因，先备份原文件，再进行修复，完成后实际测试并告诉我结果。'),
  ('总结', 'zj', '请用中文总结重点，先说结论，再列出关键依据、未解决的问题和下一步。'),
  ('润色', 'rs', '请把下面的文字改得自然、简洁，保留原意和重要细节，只返回修改后的正文。'),
  ('翻译', 'fy', '请将下面的内容翻译成中文，保留段落、代码、链接和专有名词，不要额外解释。'),
  ('检查', 'jc', '请先只读检查，按影响从大到小列出问题、依据和修复建议，先不要改文件。'),
  ('实现', 'sx', '请根据以下需求直接实现，保持现有功能可用，完成后实际验证，并告诉我入口和使用方法。'),
  ('测试', 'cs', '请验证正常情况、边界条件和失败场景，说明哪些已通过、哪些没测，以及如何复现失败。'),
  ('简短', 'jd', '请直接给结论和必要步骤，适合手机阅读，不重复背景。'),
  ('插件', 'cj', '请在本机做一个 DSH Go 原生插件，先核对支持的接口，完成隔离测试后安装，并说明用法。'),
  ('排查', 'mcp', '请只读排查 MCP 连接问题，区分未连接、缺少授权和工具未加载，隐藏密钥，给出最短处理步骤。'),
];

/// Ordinary typing stays local. Only the existing, explicit @p: picker can
/// supply a custom prompt. Never expand an arbitrary theme hint or a command.
class InlinePrompts extends TextInputFormatter {
  const InlinePrompts({this.picker});

  final MentionPickerController? picker;

  // l10n:keep Chinese-only chat shortcut. Put the gesture before the ellipsis.
  String get emptyHint => '\u2009空格补全 · ${_templates.first.$3.split('，').first}…';

  static bool _committedEnd(TextEditingValue v) =>
      v.selection.isCollapsed &&
      v.selection.extentOffset == v.text.length &&
      !(v.composing.isValid && !v.composing.isCollapsed);

  String? suggestion(TextEditingValue value) {
    if (!_committedEnd(value)) return null;
    final text = value.text;
    if (text.isEmpty) return _templates.first.$3;
    if (text.startsWith('@p:')) {
      // Read only the row already displayed by the picker. It invalidates
      // those rows synchronously when the query changes or is dismissed.
      final active = picker;
      final q = active?.query;
      if (active == null ||
          !active.isOpen ||
          q == null ||
          q.start != 0 ||
          q.end != text.length ||
          text != '@${q.query}') {
        return null;
      }
      final row = active.highlightedItem;
      if (row == null || !row.key.startsWith('p:local-pocket-kit:prompt-lookup:')) return null;
      final prompt = row.mention;
      if (prompt.trim().isEmpty || prompt.trimLeft().startsWith('/')) return null;
      return prompt;
    }
    // A bare word such as “检查” or “mcp” is ordinary prose, not a trigger.
    if (!text.startsWith(';') && !text.startsWith('；')) return null;
    final shortcut = text.substring(1).toLowerCase();
    for (final (title, code, body) in _templates) {
      if (shortcut == title || shortcut == code) return body;
    }
    return null;
  }

  TextEditingValue? accept(TextEditingValue before) {
    final prompt = suggestion(before);
    if (prompt == null) return null;
    return TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    // IMEs send editing values, not hardware key events. A selection commit,
    // paste of a whole phrase or a space inside another draft is not a shortcut.
    final text = newValue.text;
    if (text.length != oldValue.text.length + 1 ||
        !(text.endsWith(' ') || text.endsWith('\u3000')) ||
        !_committedEnd(newValue) ||
        !text.startsWith(oldValue.text)) {
      return newValue;
    }
    return accept(oldValue) ?? newValue;
  }
}

/// The ghost after a shortcut is paint only. In particular it cannot be
/// selected, saved, copied, or mistaken for an extra editable text span.
class InlinePromptGhost extends CustomPainter {
  InlinePromptGhost(this.prompts, this.input, this.style, this.scaler, this.top)
    : super(repaint: Listenable.merge([input, prompts.picker]));

  final InlinePrompts prompts;
  final TextEditingController input;
  final TextStyle style;
  final TextScaler scaler;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    if (input.text.isEmpty) return; // The TextField's native hint handles this.
    final suggestion = prompts.suggestion(input.value);
    if (suggestion == null) return;
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '…',
      text: TextSpan(
        style: style,
        children: [
          TextSpan(
            text: input.text,
            style: const TextStyle(color: Colors.transparent),
          ),
          // l10n:keep Chinese-only shortcut affordance, not part of the draft.
          TextSpan(text: '  空格补全 · ${suggestion.replaceAll(RegExp(r'\s+'), ' ')}'),
        ],
      ),
    )..layout(maxWidth: size.width);
    painter.paint(canvas, Offset(0, top));
    painter.dispose();
  }

  @override
  bool shouldRepaint(InlinePromptGhost oldDelegate) =>
      oldDelegate.prompts != prompts ||
      oldDelegate.input != input ||
      oldDelegate.style != style ||
      oldDelegate.scaler != scaler ||
      oldDelegate.top != top;
}

import 'package:dsh_app/plugins/native/native_model.dart';
import 'package:dsh_app/plugins/native/native_state.dart';
import 'package:dsh_app/state/android_features.dart';
import 'package:dsh_app/state/mention_state.dart';
import 'package:dsh_app/state/voice_state.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/composer.dart';
import 'package:dsh_app/ui/chat/inline_prompt.dart';
import 'package:dsh_app/ui/chat/mention/mention_controller.dart';
import 'package:dsh_app/ui/chat/mention/mention_text_controller.dart';
import 'package:dsh_app/ui/chat/voice/voice_bridge.dart';
import 'package:dsh_client/dsh_client.dart' show DshGoMentionItem, DshGoMentionResult;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/composer_fakes.dart';
import 'support/harness.dart';

const _prompts = InlinePrompts();
const _fix = '请检查问题原因，先备份原文件，再进行修复，完成后实际测试并告诉我结果。';

TextEditingValue _edit(String text) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: text.length),
);

void main() {
  test('only one new committed space accepts; composition, cursor edits and paste are literal', () {
    for (final space in [' ', '\u3000']) {
      expect(_prompts.formatEditUpdate(_edit(''), _edit(space)), _edit(_fix));
    }
    for (final (from, to) in [
      (_edit(''), _edit(' 测试')),
      (_edit(''), _edit('  ')),
      (_edit(''), _edit('\n')),
      (_edit(''), _edit(' ').copyWith(composing: const TextRange(start: 0, end: 1))),
      (_edit(';xf').copyWith(composing: const TextRange(start: 1, end: 3)), _edit(';xf ')),
      (_edit(';xf').copyWith(selection: const TextSelection.collapsed(offset: 1)), _edit(';xf ')),
      (_edit(';xf').copyWith(selection: const TextSelection(baseOffset: 0, extentOffset: 3)), _edit(';xf ')),
      (_edit(';xf'), _edit(';xf ').copyWith(selection: const TextSelection.collapsed(offset: 0))),
      (_edit('检查'), _edit('检查 ')),
      (_edit('mcp'), _edit('mcp ')),
      (_edit('正文;xf'), _edit('正文;xf ')),
      (_edit(' '), _edit('  ')),
      (_edit(_fix), _edit('$_fix ')),
    ]) {
      expect(_prompts.formatEditUpdate(from, to), same(to));
    }
  });

  test('ten local shortcuts work without any plugin or draft lookup', () {
    const shortcuts = {
      'xf': '修复',
      'zj': '总结',
      'rs': '润色',
      'fy': '翻译',
      'jc': '检查',
      'sx': '实现',
      'cs': '测试',
      'jd': '简短',
      'cj': '插件',
      'mcp': '排查',
    };
    final bodies = <String>{};
    for (final entry in shortcuts.entries) {
      final text = ';${entry.key}';
      final body = _prompts.suggestion(_edit(text))!;
      expect(_prompts.formatEditUpdate(_edit(text), _edit('$text ')), _edit(body));
      expect(_prompts.accept(_edit('；${entry.value}')), _edit(body));
      expect(_prompts.accept(_edit(text.toUpperCase())), _edit(body));
      bodies.add(body);
    }
    expect(bodies, hasLength(10));
    expect(_prompts.suggestion(_edit('ordinary text')), isNull);
  });

  testWidgets('only the live explicit prompt candidate can replace a picker query', (tester) async {
    final input = MentionTextController();
    const body = '先写结论，再列行动项。🖊';
    const pkg = 'local-pocket-kit';
    const id = 'prompt-lookup';
    final requests = <String>[];
    final picker = MentionPickerController(
      input: input,
      source: () => null,
      sessionId: () => null,
      localSessions: () async => [],
      recents: MentionRecents(persist: false),
      pluginSources: () => const [NativeMentionSource(package: pkg, id: id, prefix: 'p', label: '提示词')],
      queryPluginMentions: ({required query, prefix, required scope}) async {
        requests.add('$prefix:$query');
        return DshGoMentionResult(
          items: [
            DshGoMentionItem(pkg: pkg, id: id, prefix: 'p', label: query, insertText: query == '周报' ? body : ' /clear'),
          ],
        );
      },
    );
    addTearDown(input.dispose);
    addTearDown(picker.dispose);
    final prompts = InlinePrompts(picker: picker);
    input.value = _edit('普通草稿');
    await pumpFrames(tester, 3);
    expect(requests, isEmpty);
    input.value = _edit('@p:周报');
    expect(prompts.accept(input.value), isNull);
    await pumpFrames(tester, 3);
    expect(requests, ['p:周报']);
    expect(prompts.formatEditUpdate(input.value, _edit('@p:周报 ')), _edit(body));
    expect(prompts.accept(_edit('@p:别的')), isNull);
    picker.dismiss();
    expect(prompts.accept(input.value), isNull);
    input.clear();
    input.value = _edit('@p:危险');
    await pumpFrames(tester, 3);
    expect(picker.highlightedItem?.mention, ' /clear');
    expect(prompts.accept(input.value), isNull);
  });

  testWidgets('hide only the legacy prompt dock on local Chinese Android chat', (tester) async {
    const pkg = 'local-pocket-kit';
    const plugins = NativeContributions(
      plugins: [
        NativePlugin(
          package: pkg,
          composerDocks: [
            NativeDock(package: pkg, id: 'prompt-fill', title: '提示词速填'),
            NativeDock(package: pkg, id: 'other', title: '其他'),
          ],
        ),
      ],
    );
    for (final os in ['android', 'ios']) {
      final container = ProviderContainer.test(
        overrides: [
          operatingSystemProvider.overrideWithValue(os),
          nativeLocaleProvider.overrideWithValue('zh-CN'),
          nativeContributionsProvider.overrideWithValue(plugins),
        ],
      );
      final ids = container.read(nativeComposerDocksProvider('dsh')).map((d) => d.id);
      expect(ids, [if (os != 'android') 'prompt-fill', 'other']);
    }
  });

  testWidgets('Android chat shows a hint, not a draft or a second composer; space never sends', (tester) async {
    usePhoneView(tester);
    mockClipboard(tester);
    final harness = ChatHarness();
    await tester.pumpWidget(
      testApp(
        const ChatScreen(),
        overrides: [
          ...harness.overrides,
          operatingSystemProvider.overrideWithValue('android'),
          voiceBridgeProvider.overrideWithValue(FakeVoiceBridge(caps: VoiceCapabilities.none)),
        ],
      ),
    );
    await pumpFrames(tester);
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    final editor = tester.widget<TextField>(field);
    expect(editor.decoration!.hintText, _prompts.emptyHint);
    final input = editor.controller!;
    expect(input.text, isEmpty);
    await tester.showKeyboard(field);
    tester.testTextInput.updateEditingValue(_edit(' '));
    await pumpFrames(tester, 3);
    expect(input.value, _edit(_fix));
    expect(harness.controllers, isEmpty);
    expect(field, findsOneWidget);
    tester.testTextInput.updateEditingValue(_edit('$_fix '));
    expect(input.text, '$_fix ');
    input.clear();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(input.value, _edit(_fix));
    expect(harness.controllers, isEmpty);
  });

  testWidgets('only regular, empty-state chat hints may consume a space', (tester) async {
    final input = MentionTextController();
    addTearDown(input.dispose);
    for (final mode in [
      'off',
      'disconnected',
      'sync',
      'busy',
      'stop',
      'running',
      'attachment',
      'wait',
      'answer',
      'media',
      'fullscreen',
      'normal',
    ]) {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Composer(
              controller: input,
              connected: mode != 'disconnected',
              sessionReady: mode != 'sync',
              busy: mode == 'busy',
              stopping: mode == 'stop',
              running: mode == 'running',
              hasAttachments: mode == 'attachment',
              waiting: mode == 'wait',
              waitHint: mode == 'answer' ? '回答' : null,
              placeholder: mode == 'media' ? '生成' : null,
              fullscreen: mode == 'fullscreen',
              onFullscreenChanged: (_) {},
              inlinePrompts: mode == 'off' ? null : _prompts,
              onSend: () => fail('sent'),
              onStop: () => fail('stopped'),
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byType(TextField));
      input.clear();
      await tester.pump();
      final hint = tester.widget<TextField>(find.byType(TextField)).decoration!.hintText;
      expect(hint == _prompts.emptyHint, mode == 'normal', reason: mode);
      tester.testTextInput.updateEditingValue(_edit(' '));
      expect(input.text, mode == 'normal' ? _fix : ' ', reason: mode);
    }
    input.value = _edit(';zj');
    await tester.pump();
    expect(input.text, ';zj');
    tester.testTextInput.updateEditingValue(_edit(';zj '));
    expect(input.text, startsWith('请用中文总结重点'));
    input.value = _edit(' ');
    await tester.pump();
    expect(input.text, ' '); // Programmatic draft restoration bypasses the IME.
  });
}

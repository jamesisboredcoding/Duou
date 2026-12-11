import 'package:duou/ai/api.dart';
import 'package:duou/ai/blocks.dart';
import 'package:duou/main.dart';
import 'package:duou/components.dart';
import 'package:duou/state.dart';
import 'package:duou/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

Future<void> pumpFor(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('only known commands at the start are picked out', () {
    const style = TextStyle();
    expect(commandSpan('/temp what time is it', style, C.cobalt)!.children!.first.toPlainText(), '/temp');
    expect(commandSpan('  /TEMP', style, C.cobalt), isNotNull);
    expect(commandSpan('/tempo x', style, C.cobalt), isNull);
    expect(commandSpan('say /temp', style, C.cobalt), isNull);
  });

  test('server answers parse into blocks, skipping junk', () {
    final e = parseEvent({
      'type': 'answer',
      'headline': 'Leave at 14:32.',
      'done': 'Checked bus 8',
      'blocks': [
        {'type': 'steps', 'steps': [{'time': '14:32', 'title': 'Leave home', 'kind': 'start'}]},
        {'type': 'table', 'title': 'Grades', 'rows': [{'label': 'Maths', 'values': '9 10', 'total': '9.5', 'highlight': true}]},
        {'type': 'sources', 'sources': [{'name': 'stops.lt', 'meta': 'Live'}]},
        {'type': 'hologram'},
        'not a block',
      ],
      'thread': {'title': 'Trip', 'summary': 'Bus 8.', 'loose_end': 'Reminder at 14:27'},
    });
    final a = (e as AnswerEvent).answer;
    expect(a.blocks.length, 3);
    expect((a.blocks[0] as StepsBlock).steps.single.kind, StepKind.start);
    expect((a.blocks[1] as TableBlock).rows.single.isNew, isTrue);
    expect((a.blocks[2] as SourcesBlock).sources.single.$1, 'S');
    expect(a.thread, ('Trip', 'Bus 8.', 'Reminder at 14:27'));
    expect(parseEvent({'type': 'step', 'label': 'Running curl', 'code': 'curl x'}), isA<StepEvent>());
    expect(parseEvent({'type': 'done'}), isNull);
  });

  testWidgets('splash, home from the server, chat, answer, second message', (t) async {
    final fake = FakeApi();
    ai = fake;
    await t.pumpWidget(const DuouApp());
    await pumpFor(t, 2600);
    expect(find.text('Ask me to handle something'), findsOneWidget);
    expect(find.textContaining('Check-in for Berlin', findRichText: true), findsOneWidget);
    expect(app.email, 'me@test.local');

    await t.tap(find.text('Ask me to handle something'));
    await pumpFor(t, 800);
    expect(find.text('What can I take off your plate?'), findsOneWidget);

    expect(find.text('Ask for anything.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'check my grades on tamo');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await pumpFor(t, 3000);
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('Overall average'), findsOneWidget);

    // A second message keeps the first answer intact and starts a fresh, live trail.
    await t.enterText(find.byType(TextField), 'what is the weather');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await pumpFor(t, 500); // lets the scroll bring the new message to the top
    expect(find.text('what is the weather'), findsOneWidget);
    expect(find.textContaining('Thinking it over'), findsOneWidget);
    await pumpFor(t, 3000);
    expect(find.text('Maths', skipOffstage: false), findsNWidgets(2));
    expect(fake.sent, ['check my grades on tamo', 'what is the weather']);

    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a brief chip starts a chat with its prompt', (t) async {
    final fake = FakeApi();
    ai = fake;
    await t.pumpWidget(const DuouApp());
    await pumpFor(t, 2600);
    await t.tap(find.text('window seat'));
    await pumpFor(t, 3000);
    expect(fake.sent, ['Check in for Berlin with a window seat']);
    await t.pumpWidget(const SizedBox());
  });
}

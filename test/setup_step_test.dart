import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/models/play_style.dart';
import 'package:backlogforge/screens/setup_step.dart';

Widget _host({
  PlayStyle style = PlayStyle.essential,
  double budget = 0,
  required void Function(PlayStyle, double) onContinue,
  VoidCallback? onBack,
}) =>
    MaterialApp(
      home: SetupStep(
        initialStyle: style,
        initialBudget: budget,
        busy: false,
        onContinue: onContinue,
        onBack: onBack ?? () {},
      ),
    );

void main() {
  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('Continue alone keeps the pre-selected answers', (t) async {
    tall(t);
    PlayStyle? style;
    double? budget;
    await t.pumpWidget(_host(onContinue: (s, b) {
      style = s;
      budget = b;
    }));
    await t.tap(find.text('Continue'));
    expect(style, PlayStyle.essential);
    expect(budget, 0);
  });

  testWidgets('chosen style and budget are passed on', (t) async {
    tall(t);
    PlayStyle? style;
    double? budget;
    await t.pumpWidget(_host(onContinue: (s, b) {
      style = s;
      budget = b;
    }));
    await t.tap(find.text('Extended'));
    await t.tap(find.text('2 h'));
    await t.pump();
    await t.tap(find.text('Continue'));
    expect(style, PlayStyle.extended);
    expect(budget, 2);
  });

  testWidgets('a saved budget that is not a chip still shows and stays',
      (t) async {
    tall(t);
    double? budget;
    await t.pumpWidget(_host(
        style: PlayStyle.completionist,
        budget: 2.5,
        onContinue: (_, b) => budget = b));
    expect(find.text('2.5 h'), findsOneWidget);
    expect(find.text('3 h'), findsOneWidget);
    await t.tap(find.text('Continue'));
    expect(budget, 2.5);
  });

  testWidgets('Back is offered', (t) async {
    tall(t);
    var back = false;
    await t.pumpWidget(_host(onContinue: (_, _) {}, onBack: () => back = true));
    await t.tap(find.text('Back'));
    expect(back, isTrue);
  });
}

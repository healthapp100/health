import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/core/theme/app_theme.dart';
import 'package:healthcare_platform/core/widgets/design_system.dart';
import 'package:healthcare_platform/core/widgets/state_widgets.dart';

// Plain ThemeData (not AppTheme.light()) so the tests never trigger Google Fonts network loads.
Widget _host(Widget child, {Palette palette = Palette.light, bool reduceMotion = false}) {
  return MaterialApp(
    theme: ThemeData(extensions: [palette]),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('humanizeError', () {
    test('hides raw exception text behind a plain sentence', () {
      final text = humanizeError('PostgrestException(message: boom, code: 500)');
      expect(text.contains('Postgrest'), isFalse);
      expect(text.toLowerCase(), contains('try again'));
    });

    test('recognises offline failures', () {
      expect(humanizeError('SocketException: Failed host lookup'), contains('connection'));
    });

    test('recognises permission failures', () {
      expect(humanizeError('code: 42501 new row violates row-level security'), contains('access'));
    });

    test('keeps a sentence the app wrote itself', () {
      expect(humanizeError('That time has already passed.'), 'That time has already passed.');
    });
  });

  group('StatusChip', () {
    testWidgets('always shows the status as text, not only colour', (tester) async {
      await tester.pumpWidget(_host(const StatusChip(label: 'Confirmed', tone: StatusTone.info)));
      expect(find.text('Confirmed'), findsOneWidget);
    });

    testWidgets('renders in dark palette too', (tester) async {
      await tester.pumpWidget(
        _host(const StatusChip(label: 'Requested', tone: StatusTone.warning), palette: Palette.dark),
      );
      expect(find.text('Requested'), findsOneWidget);
    });
  });

  group('HoverSurface', () {
    testWidgets('fires onTap and exposes a button role', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(AppCard(onTap: () => taps++, semanticLabel: 'Open visit', child: const Text('Visit'))),
      );
      await tester.tap(find.text('Visit'));
      expect(taps, 1);
      expect(find.bySemanticsLabel('Open visit'), findsOneWidget);
    });

    testWidgets('is not focusable when it has no action', (tester) async {
      await tester.pumpWidget(_host(const AppCard(child: Text('Static'))));
      expect(find.byType(FocusableActionDetector), findsNothing);
    });
  });

  group('MetricSummaryCard', () {
    testWidgets('speaks value, unit and trend direction to screen readers', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 220,
            child: MetricSummaryCard(
              icon: Icons.bloodtype_outlined,
              label: 'Blood glucose',
              value: '112',
              unit: 'mg/dL',
              accentColor: Palette.light.pine,
              trend: const [100, 108, 112],
              onTap: () {},
            ),
          ),
        ),
      );
      expect(find.text('112'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Blood glucose, 112 mg/dL, trending up over recent readings'),
        findsOneWidget,
      );
    });
  });

  group('motion', () {
    testWidgets('AnimatedListEntry shows content immediately with reduced motion', (tester) async {
      await tester.pumpWidget(
        _host(const AnimatedListEntry(index: 3, child: Text('Row')), reduceMotion: true),
      );
      // No pump of time needed: with reduced motion the entry is fully visible on first frame.
      final fade = tester.widget<FadeTransition>(find.byType(FadeTransition).last);
      expect(fade.opacity.value, 1);
    });

    testWidgets('PulseLine finishes drawing instantly with reduced motion', (tester) async {
      await tester.pumpWidget(_host(const PulseLine(width: 200), reduceMotion: true));
      expect(tester.takeException(), isNull);
    });
  });

  group('states', () {
    testWidgets('ErrorState never prints raw exception text', (tester) async {
      await tester.pumpWidget(
        _host(const ErrorState(message: 'PostgrestException(message: boom)'), reduceMotion: true),
      );
      expect(find.textContaining('PostgrestException'), findsNothing);
      expect(find.text('That did not load'), findsOneWidget);
    });

    testWidgets('ErrorState offers retry when given one', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        _host(ErrorState(message: 'timeout', onRetry: () => retried = true), reduceMotion: true),
      );
      await tester.tap(find.text('Try again'));
      expect(retried, isTrue);
    });
  });
}

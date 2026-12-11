import 'package:affiliateclip/core/theme/app_theme.dart';
import 'package:affiliateclip/core/theme/app_tokens.dart';
import 'package:affiliateclip/core/widgets/app_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Core design system components render cleanly across dark obsidian theme',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Column(
            children: [
              const GlassPill(label: '00:16', icon: Icons.schedule_rounded),
              const StatusBadge(status: SceneStatus.awaiting),
              PrimaryButton(label: 'Buat Proyek', onPressed: () {}),
              const EmptyState(
                icon: Icons.movie_outlined,
                title: 'Belum ada proyek',
                description: 'Mulai video affiliate pertamamu',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('00:16'), findsOneWidget);
    expect(find.text('Menunggu file'), findsOneWidget);
    expect(find.text('Buat Proyek'), findsOneWidget);
    expect(find.text('Belum ada proyek'), findsOneWidget);
  });
}

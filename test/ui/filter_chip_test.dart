import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/theme/app_colors.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/widgets/app_filter_chip.dart';

void main() {
  testWidgets('Filter text stays visible and selection centers horizontally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => Align(
              alignment: Alignment.topLeft,
              child: SingleChildScrollView(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < 8; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: AppFilterChip(
                          label: Text('Bộ lọc $i'),
                          selected: selected == i,
                          onSelected: (_) => update(() => selected = i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      DefaultTextStyle.of(tester.element(find.text('Bộ lọc 0'))).style.color,
      Colors.white,
    );
    expect(
      DefaultTextStyle.of(tester.element(find.text('Bộ lọc 1'))).style.color,
      AppColors.text,
    );
    await tester.ensureVisible(find.text('Bộ lọc 4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bộ lọc 4'));
    await tester.pumpAndSettle();
    expect(selected, 4);
    expect(tester.getCenter(find.text('Bộ lọc 4')).dx, closeTo(180, 4));
    expect(
      DefaultTextStyle.of(tester.element(find.text('Bộ lọc 4'))).style.color,
      Colors.white,
    );
    expect(tester.takeException(), isNull);
  });
}

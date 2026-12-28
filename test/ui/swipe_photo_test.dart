import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/core/widgets/photo_viewer.dart';

void main() {
  testWidgets(
    'Photos page horizontally and dismiss down or with close button',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog.fullscreen(
                    child: Stack(
                      children: [
                        PageView(
                          children: const [
                            SwipePhoto(child: Text('First')),
                            SwipePhoto(child: Text('Second')),
                          ],
                        ),
                        const PhotoCloseButton(),
                      ],
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.drag(find.text('First'), const Offset(-550, 0));
      await tester.pumpAndSettle();
      expect(find.text('Second').hitTestable(), findsOneWidget);
      await tester.drag(find.text('Second'), const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Đóng ảnh'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    },
  );
}

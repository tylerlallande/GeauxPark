import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> selectMapLot(WidgetTester tester, String name) async {
  final marker = find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        (widget.properties.label?.startsWith('$name. Availability:') ?? false),
  );
  tester.widget<Semantics>(marker).properties.onTap!();
  await tester.pumpAndSettle();
}

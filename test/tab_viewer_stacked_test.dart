import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:naples/src/widgets/tab_viewer.dart';

void main() {
  testWidgets('a stacked viewer shows only the top page and its header, no tab bar', (tester) async {
    final key = GlobalKey<TabViewerState>();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TabViewer(
          key: key,
          stacked: true,
          stackHeaderBuilder: (context, tabs) => Text('header ${tabs.length}'),
          builder: (child) => child,
        ),
      ),
    ));
    final tabs = key.currentState!.tabCollection;
    tabs.add(TabItem(body: const Text('list'), title: 'List'));
    await tester.pump();
    tabs.add(TabItem(body: const Text('record'), title: 'Record'));
    await tester.pump();

    expect(find.byType(TabBar), findsNothing);
    expect(find.text('header 2'), findsOneWidget);
    expect(find.text('record'), findsOneWidget);
    expect(find.text('list'), findsNothing, reason: 'offstage below the top page');

    await tabs.removeCurrent();
    await tester.pump();
    expect(find.text('list'), findsOneWidget);
    expect(find.text('header 1'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/theme/app_theme.dart';
import '../lib/features/billing/presentation/material_statement.dart';

void main(){
  final sample=<String,dynamic>{
    'name':'Sample','bill_no':'2756','place':'Site','start_date':'2026-12-01',
    'jackey_qty':110,'sheet_qty':195,'span_qty':28,
    'return_history':[{'date':'2026-12-22','items':{'span':11}}],
  };
  test('Physical statement includes only used materials and real return dates',()async{
    final r=MaterialReport(sample);
    expect(r.summary.length,3);
    expect(r.summary.last,['Span','28','11','17']);
    expect(r.totals,['Total','333','11','322']);
    expect(r.returns.single,['22 Dec 2026','Span','11']);
    expect((await r.pdf()).length,greaterThan(1000));
  });
  test('Extra loads and separate returns retain their own dates',(){
    final r=MaterialReport({...sample,
      'additional_history':[{'date':'2026-12-20','items':{'span':5}}],
      'return_history':[...sample['return_history'],{'date':'2026-12-25','items':{'span':2}}]});
    expect(r.totals,['Total','338','13','325']);
    expect(r.deliveries.first,['20 Dec 2026','Span','Added','5']);
    expect(r.returns.first,['25 Dec 2026','Span','2']);
  });
  testWidgets('Narrow layout shows returns and switches to deliveries',(tester)async{
    tester.view.physicalSize=const Size(320,760);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme:buildTheme(Brightness.dark),home:Scaffold(
      body:SingleChildScrollView(padding:const EdgeInsets.all(16),child:BillMaterialStatement(sample)))));
    expect(find.text('22 Dec 2026'),findsOneWidget);
    await tester.tap(find.text('Deliveries'));
    await tester.pumpAndSettle();
    expect(find.text('First'),findsNWidgets(3));
    expect(find.text('22 Dec 2026'),findsNothing);
    expect(find.text('322 pcs'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
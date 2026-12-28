import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../lib/core/providers.dart';
import '../lib/core/theme/app_theme.dart';
import '../lib/core/theme/glass_design.dart';
import '../lib/features/billing/presentation/bills_screen.dart';
import '../lib/features/column_box/data/column_box_repository.dart';
import '../lib/features/office.dart';

void main(){
  final rental=<String,dynamic>{'bill_no':'42','mobile':'9000000000','name':'Test rental','start_date':'2026-01-01','jackey_qty':1};
  Widget app(Widget screen)=>ProviderScope(overrides:[
    billsProvider.overrideWith((ref)=>Stream.value([rental])),
    customBillsProvider.overrideWith((ref)=>Stream.value([<String,dynamic>{'bill_no':'C2','name':'Test shop','sheet_qty':2}])),
    columnBoxBillsProvider.overrideWith((ref)=>Stream.value([])),
    settingsProvider.overrideWith((ref)=>Stream.value([])),
    expensesProvider.overrideWith((ref)=>Stream.value([])),
  ],child:MaterialApp(theme:buildTheme(),home:screen));
  testWidgets('Unified bill filters and five destinations fit a narrow screen',(tester)async{
    tester.view.physicalSize=const Size(320,720);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(Scaffold(body:const BillsScreen(),
      bottomNavigationBar:GlassBottomNavigation(index:1,onSelected:(_){}))));
    await tester.pumpAndSettle();
    expect(find.text('Test rental'),findsOneWidget);
    expect(find.text('Inventory'),findsOneWidget);
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(find.text('Test shop'),findsOneWidget);
    expect(find.text('Test rental'),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Customer opens account and can start a split receipt',(tester)async{
    await tester.pumpWidget(app(const CustomersScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test rental'));
    await tester.pumpAndSettle();
    expect(find.text('Receive payment'),findsOneWidget);
    expect(find.text('Rental balance'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Cash book includes dated expenses control',(tester)async{
    await tester.pumpWidget(app(const CashBook()));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'),findsOneWidget);
  });
}

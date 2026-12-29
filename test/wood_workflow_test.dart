import '../lib/features/billing/domain/billing_calculator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/theme/app_theme.dart';
import '../lib/features/billing/presentation/bill_form_screen.dart';

void main(){
  test('Incomplete amounts and partial expressions cannot be saved',(){
    expect(validWoodEntry('6*7+7*5'),isTrue);
    expect(validWoodEntry('6×7+7x5'),isTrue);
    for(final text in ['6*7+7*','6*7+','6*-2','7*2.5','6*0']){
      expect(validWoodEntry(text),isFalse);
    }
  });
  testWidgets('Enter wood, check charge and review on a small phone',(tester)async{
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(320,800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(child:MaterialApp(theme:buildTheme(Brightness.dark),
      home:const BillFormScreen(initialBill:{'name':'Example','bill_no':'12','cycle_days':30}))));
    Future<void> tap(String text)async{
      await tester.tap(find.text(text));await tester.pumpAndSettle();
    }
    await tap('Continue to materials');
    await tap('Wood & runner');
    await tap('12 Ft Wood');
    await tester.enterText(find.byKey(const ValueKey('wood_12')),'6*7+7*5');
    await tester.pumpAndSettle();
    expect(find.textContaining('12 pcs'),findsOneWidget);
    expect(find.textContaining('77.0 ft'),findsOneWidget);
    expect(find.text('₹1,386.00'),findsWidgets);
    await tap('Continue to charges');
    expect(find.text('Outbound'),findsOneWidget);
    await tap('Review bill');
    expect(find.text('First cycle total'),findsOneWidget);
    expect(find.text('₹1,386.00'),findsWidgets);
    expect(tester.takeException(),isNull);
  });
}

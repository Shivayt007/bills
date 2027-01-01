import '../lib/core/widgets/common.dart' show DeleteRecordButton;
import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/providers.dart';
import '../lib/core/theme/app_theme.dart';
import '../lib/features/billing/presentation/bill_detail_screen.dart';
import '../lib/features/billing/presentation/bill_form_screen.dart';
import '../lib/features/billing/presentation/bill_navigation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(()async{
    final fontFile=File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
    if(await fontFile.exists()){
      final font=FontLoader('PreviewSans')..addFont(fontFile.readAsBytes().then((b)=>ByteData.sublistView(b)));
      await font.load();
    }
    final iconFile=File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if(await iconFile.exists()){
      final icons=FontLoader('MaterialIcons')..addFont(iconFile.readAsBytes().then((b)=>ByteData.sublistView(b)));
      await icons.load();
    }
  });
  final bill=<String,dynamic>{'bill_no':'2504','name':'Suriya','mobile':'9361354349','place':'Thanjavur','start_date':'2026-10-01','cycle_days':30,'status':'open','jackey_qty':100,'sheet_qty':100,'span_qty':100,'advance_amount':1000,'payments':<Map<String,dynamic>>[],'return_history':<Map<String,dynamic>>[],'additional_history':<Map<String,dynamic>>[]};
  Widget app(Widget home,{Map<String,dynamic>? fetched})=>ProviderScope(overrides:[billsProvider.overrideWith((ref)=>Stream.value(<Map<String,dynamic>>[])),billDetailProvider('2504').overrideWith((ref)async=>fetched),isAdminProvider.overrideWith((ref)async=>false)],child:MaterialApp(theme:buildTheme().copyWith(textTheme:buildTheme().textTheme.apply(fontFamily:'PreviewSans'),filledButtonTheme:FilledButtonThemeData(style:buildTheme().filledButtonTheme.style?.copyWith(textStyle:const WidgetStatePropertyAll(TextStyle(fontFamily:'PreviewSans',fontWeight:FontWeight.w700))))),home:home));
  testWidgets('Customer account expands after scrolling without sharing scroll state',(tester)async{
    tester.view.physicalSize=const Size(320,720);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(const BillDetailScreen(billNo:'2504'),fetched:bill));
    await tester.pumpAndSettle();
    expect(find.text('Customer details'),findsNothing);
    expect(find.text('9361354349'),findsOneWidget);
    final list=find.byKey(const PageStorageKey('bill-2504-summary'));
    await tester.drag(list,const Offset(0,-1100));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View customer bills'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View customer bills'));
    await tester.pumpAndSettle();
    expect(find.text('Current'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('View bill fetches exact bill and back preserves the source route',(tester)async{
    await tester.pumpWidget(app(const Scaffold(body:ViewBillButton(billNo:'2504')),fetched:bill));
    await tester.tap(find.text('View bill'));await tester.pumpAndSettle();
    expect(find.text('Bill #2504'),findsOneWidget);
    expect(find.text('Amount due'),findsOneWidget);
    await tester.pageBack();await tester.pumpAndSettle();expect(find.text('View bill'),findsOneWidget);
  });
  testWidgets('Deleted bill ends loading and shows Bill not found',(tester)async{
    await tester.pumpWidget(app(const BillDetailScreen(billNo:'2504')));await tester.pumpAndSettle();expect(find.text('Bill not found'),findsOneWidget);
  });
  for(final width in [320.0,390.0]){
    testWidgets('Bill details fits $width and keeps bill actions visible',(tester)async{
      tester.view.physicalSize=Size(width,844);tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
      final boundary=GlobalKey();
      await tester.pumpWidget(app(RepaintBoundary(key:boundary,child:const BillDetailScreen(billNo:'2504')),fetched:bill));await tester.pumpAndSettle();expect(tester.takeException(),isNull);
      if(width==390){
        tester.view.physicalSize=Size(width,1800);
        await tester.pumpAndSettle();
        await tester.runAsync(()async{
          final image=await (boundary.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);
          final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
          await Directory('build/previews').create(recursive:true);
          await File('build/previews/bill-details.png').writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      tester.view.physicalSize=Size(width,844);await tester.pumpAndSettle();
      expect(find.text('Amount due'), findsOneWidget);
      expect(find.text('Receive payment'), findsOneWidget);
      for (final entry in const {
        'Cycles': 'Rental cycles',
        'Materials': 'With customer',
        'Payments': 'Payment history',
        'Summary': 'Amount due',
      }.entries) {
        await tester.tap(find.text(entry.key));
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget);
        expect(find.text('Invoice'), findsOneWidget);
        expect(find.text('Issue items').hitTestable(),findsOneWidget);
        expect(find.text('Receive payment').hitTestable(),findsOneWidget);
        expect(find.text(entry.key=='Materials'?'Issue items':'Receive payment').hitTestable(),findsOneWidget);
        expect(find.text('Return items').hitTestable(),findsOneWidget);
        if (entry.key == 'Materials') {
          expect(find.text('Return items'), findsOneWidget);
          expect(find.text('Issued'), findsOneWidget);
          expect(find.text('First 100'),findsWidgets);
          expect(find.text('Total · 300 issued'),findsOneWidget);
          expect(tester.widget<ExpansionTile>(find.widgetWithText(ExpansionTile,'Jackey').first).key,isA<PageStorageKey<String>>());
        }
        expect(tester.takeException(), isNull);
      }
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('Edit bill form fits a narrow screen and keeps bill number fixed',(tester)async{
    tester.view.physicalSize=const Size(320,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(child:MaterialApp(theme:buildTheme(),
      home:BillFormScreen(initialBill:bill))));
    await tester.pumpAndSettle();
    expect(find.text('Edit bill #2504'),findsOneWidget);
    expect(find.text('Bill number'),findsOneWidget);
    expect(find.text('Continue to materials'),findsOneWidget);
    await tester.drag(find.byType(SingleChildScrollView).first,const Offset(0,-450));
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
  });
  testWidgets('Custom bill deletion supports undo, timeout and immediate confirmation', (tester) async {
    int deletes = 0;
    await tester.pumpWidget(app(Scaffold(body: DeleteRecordButton('custom bill #C1', () async {
      deletes++;
    }))));
    Future<void> begin() async {
      await tester.tap(find.byTooltip('Delete custom bill #C1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pump();
    }
    await begin();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    expect(deletes, 0);
    await begin();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(deletes, 1);
    expect(find.text('Undo'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await begin();
    await tester.tap(find.text('Delete now'));
    await tester.pumpAndSettle();
    expect(deletes, 2);
  });

  testWidgets('Trip cards update independently on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(BillFormScreen(initialBill: {
      ...bill, 'transport_up_charge': 1500, 'transport_down_charge': 400,
      'transport_up_trips': 1, 'transport_down_trips': 0,
    })));
    await tester.pumpAndSettle();
    for (final label in ['Continue to materials','Continue to charges']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    String subtotal(String key) => tester.widget<Text>(find.byKey(ValueKey('subtotal-$key'))).data!;
    expect(subtotal('up'),'₹1,500.00');
    await tester.tap(find.byTooltip('Add one Outbound'));
    await tester.pumpAndSettle();
    expect(subtotal('up'),'₹3,000.00');
    expect(subtotal('down'),'₹0.00');
    expect(tester.takeException(),isNull);
  });

  testWidgets('Material stepper updates the first-cycle estimate without changing the rate',(tester)async{
    tester.view.physicalSize=const Size(390,1400);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final copy=<String,dynamic>{...bill,'jackey_qty':0,'sheet_qty':0,'span_qty':0};
    await tester.pumpWidget(ProviderScope(child:MaterialApp(theme:buildTheme(),
      home:BillFormScreen(initialBill:copy))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to materials'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add one Jackey'));
    await tester.pumpAndSettle();
    expect(find.text('₹65.0 per cycle'),findsOneWidget);
    await tester.scrollUntilVisible(find.text('Estimated first cycle'),300,
      scrollable:find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('₹65.00'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Dark bill details keeps actions and totals readable',(tester)async{
    tester.view.physicalSize=const Size(390,1500);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary=GlobalKey();
    final dark=buildTheme(Brightness.dark);
    await tester.pumpWidget(ProviderScope(overrides:[
      billsProvider.overrideWith((ref)=>Stream.value(<Map<String,dynamic>>[])),
      billDetailProvider('2504').overrideWith((ref)async=>bill),
      isAdminProvider.overrideWith((ref)async=>false),
    ],child:MaterialApp(theme:dark.copyWith(
      textTheme:dark.textTheme.apply(fontFamily:'PreviewSans')),
      home:RepaintBoundary(key:boundary,
        child:const BillDetailScreen(billNo:'2504')))));
    await tester.pumpAndSettle();
    expect(find.text('Receive payment'),findsWidgets);
    expect(tester.takeException(),isNull);
    await tester.runAsync(()async{
      final image=await (boundary.currentContext!.findRenderObject()
        as RenderRepaintBoundary).toImage(pixelRatio:2);
      final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
      await Directory('build/previews').create(recursive:true);
      await File('build/previews/bill-details-dark.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}

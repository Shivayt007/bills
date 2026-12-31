import '../lib/features/inventory/presentation/inventory_screen.dart';
import '../lib/features/reports/presentation/reports_screen.dart';
import '../lib/features/column_box/data/column_box_repository.dart';
import '../lib/features/notifications/presentation/notifications_screen.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/providers.dart';
import '../lib/core/theme/app_theme.dart';
import '../lib/features/office.dart';
import '../lib/features/custom_bills/presentation/custom_bill_screen.dart';
import '../lib/features/slips/presentation/slips_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fontFile = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
    if (await fontFile.exists()) {
      await (FontLoader('PreviewSans')
        ..addFont(fontFile.readAsBytes().then((bytes) => ByteData.sublistView(bytes)))).load();
    }
    final iconFile = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (await iconFile.exists()) {
      await (FontLoader('MaterialIcons')
        ..addFont(iconFile.readAsBytes().then((bytes) => ByteData.sublistView(bytes)))).load();
    }
  });
 for(final mode in Brightness.values){
 testWidgets('Accounts, shop bills and delivery in $mode',(tester)async{
 tester.view.physicalSize=Size(mode==Brightness.dark?320:390,820);
 tester.view.devicePixelRatio=1;
 addTearDown(tester.view.resetPhysicalSize);
 addTearDown(tester.view.resetDevicePixelRatio);
 final boundary=GlobalKey();
 final theme=buildTheme(mode);
 final rows=<Map<String,dynamic>>[for(final (i,name) in ['Kumar','Selva','Ravi','Meena','Bala'].indexed)
 {'name':name,'bill_no':'${2517+i}','mobile':'000000000$i','pending':i==4?0:18500-i*3200,'total_paid':0,'payments':[],'status':'open'}];
 Future<void> show(Widget screen)async{
 await tester.pumpWidget(const SizedBox.shrink());
 await tester.pumpWidget(ProviderScope(key:UniqueKey(),overrides:[
 billsProvider.overrideWith((ref)=>Stream.value(rows)),
 columnBoxBillsProvider.overrideWith((ref)=>Stream.value([])),
 expensesProvider.overrideWith((ref)=>Stream.value([])),
 inventoryProvider.overrideWith((ref)=>Stream.value([])),
 movementProvider.overrideWith((ref)=>Stream.value([])),
 hydratedBillsProvider.overrideWith((ref)=>rows),
 settingsProvider.overrideWith((ref)=>Stream.value([])),
 slipsProvider.overrideWith((ref)=>Stream.value([])),
 challansProvider.overrideWith((ref)=>Stream.value([])),
 customBillsProvider.overrideWith((ref)=>Stream.value([<String,dynamic>{'name':'Kumar','place':'Demo site','bill_no':'C1','jackey_qty':80,'jackey_rate':70,'loading_charge':1850,'payments':[]},<String,dynamic>{'name':'Selva','bill_no':'C2','sheet_qty':20}]))
 ],child:RepaintBoundary(key:boundary,child:MaterialApp(theme:theme.copyWith(textTheme:theme.textTheme.apply(fontFamily:'PreviewSans')),home:screen))));
 await tester.pumpAndSettle();
 }
 Future<void> tap(String s)async{await tester.tap(find.text(s).first);await tester.pumpAndSettle();}
 Future<void> snap(String name)async{
 expect(tester.takeException(),isNull);
 await tester.runAsync(()async{
 final image=await (boundary.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);
 final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
 await Directory('build/previews').create(recursive:true);
 await File('build/previews/$name-${mode.name}.png').writeAsBytes(bytes!.buffer.asUint8List());
 image.dispose();
 });
 }
 await show(const CustomersScreen());
 await snap('customers');
 await tap('Kumar');
 await snap('account');
 await tap('Ledger');
 expect(find.text('Rental deposits held'),findsOneWidget);
 expect(find.text('Deposits'),findsOneWidget);
 expect(find.text('No payments yet'),findsOneWidget);
 await show(const CustomBillScreen());
 await snap('shop');
 await tap('Kumar');
 expect(find.text('Advance (one rent)'),findsOneWidget);
 await snap('shop-detail');
 await tap('Invoice');
 expect(find.text('Share image'),findsOneWidget);
 expect(find.text('Loading'),findsOneWidget);
 await snap('custom-invoice');
 await show(const ReportsScreen());
 await snap('reports');
 await tap('Day');
 await show(const InventoryScreen());
 await snap('inventory');
 await tap('Stock');
 expect(find.text('Material stock'),findsOneWidget);
 await show(const SlipsScreen());
 await tap('New document');
 await tap('DELIVERY');
 await snap('delivery');
 await tap('Continue');
 await tester.tap(find.byIcon(Icons.add_circle_outline).first);
 await tester.pumpAndSettle();
 await tap('Review');
 expect(find.text('Jackey'),findsOneWidget);
 await show(Scaffold(body:Padding(padding:const EdgeInsets.all(32),child:ReminderActions(hasPhone:true,call:(){},message:(){},view:(){}))));
 expect(tester.getCenter(find.text('Call')).dy,tester.getCenter(find.text('WhatsApp')).dy);
 expect(tester.getCenter(find.text('Call')).dy,tester.getCenter(find.text('View bill')).dy);
 expect(tester.takeException(),isNull);
 });
 }
}

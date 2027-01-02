import '../../../core/shop_language.dart';
import '../../billing/presentation/bill_navigation.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../../core/theme/app_theme.dart';

import '../../customer_book.dart';
import '../../office.dart' show expensesProvider;
import '../../column_box/data/column_box_repository.dart';
import '../../billing/domain/billing_calculator.dart';
import '../../../core/theme/glass_design.dart';
import '../../../core/widgets/records.dart';

class ReportsScreen extends ConsumerStatefulWidget {
 const ReportsScreen({super.key});
 @override ConsumerState<ReportsScreen> createState()=>_ReportsState();
}
class _ReportsState extends ConsumerState<ReportsScreen>{
 DateTime date=shopDay();
 bool month=true;
 @override Widget build(BuildContext context){
   final sources=<AsyncValue<dynamic>>[ref.watch(billsProvider),ref.watch(customBillsProvider),ref.watch(columnBoxBillsProvider),ref.watch(expensesProvider)];
   if(sources.any((s)=>s.hasError||!s.hasValue)){
     return Scaffold(appBar:AppBar(title:const ShopText('Reports')),body:Center(child:sources.any((s)=>s.hasError)?
       TextButton(onPressed:(){ref.invalidate(billsProvider);ref.invalidate(customBillsProvider);ref.invalidate(columnBoxBillsProvider);ref.invalidate(expensesProvider);},child:const ShopText('Retry report')):const CircularProgressIndicator()));
   }
   final book=ref.watch(bookProvider),p=AppPalette.of(context);
   final active=book.where((b)=>b['kind']=='Rental'&&b['status']!='closed');
   final prefix=dateKey(date).substring(0,month?7:10);
   final payments=paymentBook(book).where((e)=>"${e['payment_date']}".startsWith(prefix)).toList();
   final expenses=ref.watch(expensesProvider).requireValue.where((e)=>"${e['date']}".startsWith(prefix)).toList();
   final received=sumField(payments,'amount'),spent=sumField(expenses,'amount');
   final groups=<String,List<BookRow>>{};
   for(final payment in payments){
     groups.putIfAbsent("${payment['method']??'Unspecified'}",()=>[]).add(payment);
   }
   final rows=<BookRow>[...payments,for(final e in expenses){...e,'kind':'Expense','payment_date':e['date']}]
     ..sort((a,b)=>"${b['payment_date']}".compareTo("${a['payment_date']}"));
   return Scaffold(appBar:AppBar(title:const ShopText('Business reports'),actions:[
     IconButton(tooltip:'Share period CSV',icon:const Icon(Icons.ios_share_outlined),onPressed:rows.isEmpty?null:()=>_export(rows,prefix))
   ]),body:AppPageWidth(child:ListView(padding:const EdgeInsets.fromLTRB(16,6,16,80),children:[
     SegmentedButton<bool>(showSelectedIcon:false,segments:const [ButtonSegment(value:false,label:ShopText('Day')),ButtonSegment(value:true,label:ShopText('Month'))],
       selected:{month},onSelectionChanged:(s)=>setState(()=>month=s.first)),
     ListTile(leading:const Icon(Icons.calendar_today_outlined),title:ShopText(month?displayDate(date).substring(3):displayDate(date)),
       trailing:const Icon(Icons.expand_more),onTap:()async{
         final picked=await showDatePicker(context:context,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));
         if(mounted&&picked!=null)setState(()=>date=picked);
       }),
     MidnightBalance(label:'Collections less expenses',amount:moneyLabel(moneyRound(received-spent)),
       footer:ShopText('Received ${moneyLabel(received)}   ·   Spent ${moneyLabel(spent)}',style:const TextStyle(color:Colors.white))),
     const SizedBox(height:10),
     const ShopText('Dated rental and shop payments only. Excludes refundable deposits and undated box payments.'),
     for(final g in groups.entries)DetailLine('${g.key} · ${g.value.length}',moneyLabel(sumField(g.value,'amount'))),
     const SectionTitle('Current balances'),
     GlassCard(child:Column(children:[
       DetailLine('Active rental charges',moneyLabel(sumField(active,'total_due'))),
       DetailLine('Active rentals paid',moneyLabel(sumField(active,'total_paid'))),
       for(final kind in ['Rental','Shop','Box'])
         DetailLine('$kind due',moneyLabel(sumField(book.where((b)=>b['kind']==kind),'pending'))),
       const Divider(),DetailLine('Total due',moneyLabel(sumField(book,'pending'))),
       DetailLine('Rental deposits held',moneyLabel(heldDeposit(book)))
     ])),
     const SectionTitle('Period activity'),
     if(rows.isEmpty)const ShopText('No dated payments or expenses in this period.'),
     for(final row in rows)ListTile(contentPadding:EdgeInsets.zero,
       leading:Icon(row['kind']=='Expense'?Icons.north_east:Icons.south_west,color:row['kind']=='Expense'?p.danger:p.positive),
       title:ShopText(row['kind']=='Expense'?"${row['note']}":"${row['name']} · ${row['kind']} #${row['bill_no']}"),
       subtitle:ShopText("${displayDate(row['payment_date'])} · ${moneyLabel(row['amount'])} · ${row['method']??'Expense'}"),
       onTap:row['kind']=='Expense'?null:()=>openBill(context,"${row['bill_no']}",isCustom:row['isCustom']==true)),
     const SectionTitle('Active equipment rent'),
     for(final s in materialCatalog)DetailLine(s.label,moneyLabel(active.fold<double>(0,(v,b){
       final cycle=(b['cycles'] as List?)?.lastOrNull;
       return v+moneyRound(amountOf(cycle?['snapshot_qty']?[s.key])*billRate(b,s));
     })))
   ])));
 }
}
Future<void> _export(List<BookRow> rows,String prefix)async{
 String quote(Object? value){
   final text="${value??''}".replaceAll('"','""');
   final safe=RegExp(r'^[=+@-]').hasMatch(text.trimLeft())?"'$text":text;
   return '"$safe"';
 }
 final lines=['Date,Type,Bill,Customer,Mobile,Amount,Method,Note',
   for(final r in rows)[r['payment_date'],r['kind'],r['bill_no'],r['name'],r['mobile'],r['amount'],r['method'],r['note']].map(quote).join(',')];
 await SharePlus.instance.share(ShareParams(files:[XFile.fromData(utf8.encode(lines.join('\r\n')),mimeType:'text/csv')],fileNameOverrides:['SA-report-$prefix.csv']));
}

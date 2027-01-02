import '../core/shop_language.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../core/providers.dart';
import '../core/widgets/common.dart';
import 'billing/domain/billing_calculator.dart';

int paise(num value) => (value * 100).round();

int splitCredit(int received, int applied, int held, bool credit) {
  final remaining = received - applied - held;
  if (held < 0 || applied < 0 || remaining < 0) {
    throw const FormatException('The split exceeds the amount received.');
  }
  if (remaining > 0 && !credit) {
    throw const FormatException('Assign the remaining amount or choose customer credit.');
  }
  return remaining;
}

List<Map<String,dynamic>> payableRecords(List<Map<String,dynamic>> docs) =>
    docs.where((doc) {
      final r = doc['value'];
      return r is Map && r['kind']=='split_payment_receipt' &&
          r['status']=='active' && r['payable'] is Map;
    }).toList();

double pendingPayables(List<Map<String,dynamic>> docs) => docs
    .where((d)=>d['value']['payable']['status']=='pending')
    .fold<int>(0,(n,d)=>n+paise(d['value']['payable']['amount']))/100;

class MoneyToGive extends ConsumerWidget {
  const MoneyToGive({super.key});
  @override
  Widget build(BuildContext context,WidgetRef ref) {
    final data=ref.watch(settingsProvider);
    return ListTile(
      contentPadding:EdgeInsets.zero,
      leading:const Icon(Icons.outbox_outlined),
      title:const ShopText('Money to give'),
      subtitle:ShopText(data.when(data:(rows)=>moneyLabel(pendingPayables(payableRecords(rows))),
        loading:()=>'Loading…',error:(_,__)=>'Unavailable')),
      trailing:const Icon(Icons.chevron_right),
      onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const PayablesScreen())),
    );
  }
}

class PayablesScreen extends ConsumerWidget {
  const PayablesScreen({super.key});
  Future<void> settle(BuildContext context,WidgetRef ref,Map<String,dynamic> doc) async {
    final r=doc['value'] as Map;
    final p=r['payable'] as Map;
    final ok=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(
      title:const ShopText('Confirm payment'),
      content:ShopText("Have you already paid ${moneyLabel(p['amount'])} to ${p['name']}? This records the payment only."),
      actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const ShopText('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(d,true),child:const ShopText('Mark as paid'))]));
    if(ok!=true || !context.mounted)return;
    try{
      final now=DateTime.now().toUtc().toIso8601String();
      final uid=ref.read(authRepositoryProvider).currentUser!.uid;
      await ref.read(billingRepositoryProvider).checkedWrite('settings',doc,{
        ...doc,'value':{...r,'updated_at':now,'payable':{...p,'status':'paid','paid_at':now,'paid_by':uid}}});
    }catch(e){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Could not mark paid: $e')));
    }
  }
  @override Widget build(BuildContext context,WidgetRef ref)=>Scaffold(
    appBar:AppBar(title:const ShopText('Payables')),
    body:ref.watch(settingsProvider).when(loading:()=>const LoadingCards(),
      error:(_,__)=>const Center(child:ShopText('Could not load payables')),
      data:(rows){
        final docs=payableRecords(rows);
        return ListView(padding:const EdgeInsets.all(16),children:[
          ShopText('Money to give · ${moneyLabel(pendingPayables(docs))}',style:Theme.of(context).textTheme.titleLarge),
          if(docs.isEmpty)const ListTile(title:ShopText('No payables yet')),
          for(final state in ['pending','paid'])
            for(final doc in docs.where((d)=>d['value']['payable']['status']==state))
              Builder(builder:(context){
                final r=doc['value'],p=r['payable'];
                final due=p['due']??'';
                final paid=state=='paid';
                final late=!paid && due!='' && due.compareTo(dateKey(shopDay()))<0;
                return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,children:[
                    ShopText("${p['name']} · ${moneyLabel(p['amount'])}",style:Theme.of(context).textTheme.titleMedium),
                    ShopText("${p['reason']} ${p['mobile']??''}"),
                    ShopText("From ${r['customer_name']} · ${displayDate(r['payment_date'])}"),
                    ShopText(paid?"Paid · ${displayDate(dateKey(shopDay(DateTime.parse(p['paid_at']))))}":
                      "${late?'Overdue':'Pending'}${due==''?'':' · ${displayDate(due)}'}",
                      style:TextStyle(color:late?Theme.of(context).colorScheme.error:Theme.of(context).colorScheme.primary)),
                    if(!paid)OutlinedButton(onPressed:()=>settle(context,ref,doc),child:const ShopText('Mark as paid')),
                  ])));
              }),
        ]);
      }));
}

String receiptId(Map p,int index)=>"${p['receipt_key']??p['payment_id']??'entry-${index+1}'}";

List<Map<String,dynamic>> receiptRows(List payments,Map<String,Map> saved){
  final groups=<String,Map<String,dynamic>>{};
  for(final entry in payments.asMap().entries){
    final p=entry.value as Map;
    final key=receiptId(p,entry.key);
    final row=groups.putIfAbsent(key,()=>{'id':key,'date':p['payment_date']??p['date']??'',
      'method':p['payment_source']??p['method']??'—','ref':p['transaction_reference']??'',
      'applied':0,'cycles':<String>[]});
    row['applied']+=paise(p['amount']??0);
    if(p['cycle_index']!=null)(row['cycles'] as List).add("#${p['cycle_index']}");
  }
  for(final r in groups.values){
    final doc=saved[r['id']];
    final held=doc?['payable'];
    r['received']=doc==null?r['applied']:paise(doc['amount']);
    r['held']=held==null?0:paise(held['amount']);
    r['person']=held?['name']??'';
    r['credit']=paise(doc?['credit']??0);
    r['other']=r['received']-r['held']-r['credit']-r['applied'];
    if(r['other']<0)throw StateError('Receipt and bill totals disagree. Review the payment.');
  }
  return groups.values.toList()..sort((a,b)=>a['date'].toString().compareTo(b['date'].toString()));
}

Future<void> showReceipt(BuildContext context,WidgetRef ref,Map bill,num balance,{int? index,bool custom=false})async{
  final payments=bill['payments'] as List;
  final saved=<String,Map>{};
  final repo=ref.read(billingRepositoryProvider);
  try{
    final keys=payments.map((p)=>p['receipt_key']).whereType<String>().toSet();
    for(final key in keys){
      final doc=(await repo.get('settings',key))?['value'];
      if(doc is! Map || doc['status']!='active')throw StateError('Split receipt unavailable. Refresh before sharing.');
      final expected=(doc['allocations'] as List).where((a)=>a['store']==(custom?'customBills':'bills') &&
        a['bill_no'].toString()==bill['bill_no'].toString()).fold<int>(0,(v,a)=>v+paise(a['amount']));
      final actual=payments.where((p)=>p['receipt_key']==key).fold<int>(0,(v,p)=>v+paise(p['amount']));
      if(expected!=actual)throw StateError('Split payment changed. Check the original receipt.');
      saved[key]=doc;
    }
    final all=receiptRows(payments,saved);
    final selected=index==null?all:all.where((r)=>r['id']==receiptId(payments[index],index)).toList();
    if(context.mounted)await Navigator.push(context,MaterialPageRoute(builder:(_)=>_Receipt(
      bill,selected,balance,all.fold<int>(0,(v,r)=>v+(r['applied'] as int)),index==null,custom)));
  }catch(e){
    if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Cannot prepare receipt: $e')));
  }
}

class _Receipt extends StatefulWidget {
  const _Receipt(this.bill,this.rows,this.balance,this.total,this.overall,this.custom);
  final Map bill;
  final List<Map<String,dynamic>> rows;
  final num balance;
  final int total;
  final bool overall,custom;
  @override State<_Receipt> createState()=>_ReceiptState();
}

class _ReceiptState extends State<_Receipt>{
  late final keys=List.generate((widget.rows.length+4)~/5,(_)=>GlobalKey());
  bool busy=false;
  static const navy=Color(0xff102648);
  String cash(int n)=>moneyLabel(n/100);
  Future<void> export(String action)async{
    setState(()=>busy=true);
    try{
      await WidgetsBinding.instance.endOfFrame;
      final pdf=pw.Document();
      final files=<XFile>[];
      for(final entry in keys.asMap().entries){
        final boundary=entry.value.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image=await boundary.toImage(pixelRatio:3);
        final Uint8List bytes=(await image.toByteData(format:ui.ImageByteFormat.png))!.buffer.asUint8List();
        image.dispose();
        if(action=='Image'){
          files.add(XFile.fromData(bytes,mimeType:'image/png',name:'Receipt-${entry.key+1}.png'));
        }else{
          final img=pw.MemoryImage(bytes);
          pdf.addPage(pw.Page(pageFormat:PdfPageFormat.a4,margin:const pw.EdgeInsets.all(22),
            build:(_)=>pw.Center(child:pw.Image(img,fit:pw.BoxFit.contain))));
        }
      }
      if(action=='Image'){
        await SharePlus.instance.share(ShareParams(files:files));
      }else if(action=='Print'){
        await Printing.layoutPdf(onLayout:(_)=>pdf.save());
      }else{
        await Printing.sharePdf(bytes:await pdf.save(),filename:'SA-Traders-receipt.pdf');
      }
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Export failed: $e')));
    }finally{if(mounted)setState(()=>busy=false);}
  }

  Widget line(List<String> cells,{Color? fill,bool bold=false})=>Container(
    decoration:BoxDecoration(color:fill,border:const Border(bottom:BorderSide(color:Color(0xffdce4ed)))),
    padding:const EdgeInsets.symmetric(horizontal:6,vertical:10),
    child:Row(children:[for(final e in cells.asMap().entries)
      Expanded(flex:e.key==1?4:5,child:Align(alignment:e.key>=2?Alignment.centerRight:Alignment.centerLeft,
        child:FittedBox(fit:BoxFit.scaleDown,child:ShopText(e.value,style:TextStyle(fontSize:13,
          fontWeight:bold?FontWeight.bold:FontWeight.normal)))))]));
  Widget page(int i){
    LanguageUpdates.watch(context); final b={...widget.bill,"name":billPerson(widget.bill,Output.receipt),"place":billPerson(widget.bill,Output.receipt,site:true)};
    final rows=widget.rows.skip(i*5).take(5);
    final label=widget.custom?'Bill':'Rent';
    final code=widget.overall?'Statement':widget.rows.first['id'];
    return RepaintBoundary(key:keys[i],child:Container(color:Colors.white,padding:const EdgeInsets.all(18),
      child:DefaultTextStyle(style:const TextStyle(color:navy,fontSize:14,height:1.4),child:Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          const ShopText('S.A TRADERS',style:TextStyle(fontSize:23,fontWeight:FontWeight.w800)),
          const ShopText('Scaffolding & Centring Rentals'),
          const Divider(color:Color(0xff078779),thickness:2,height:24),
          ShopText(widget.overall?'Overall payment receipt':'Payment receipt',style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
          ShopText("Bill #${b['bill_no']} · ${b['name']}"),
          ShopText("${b['mobile']??''}  ·  ${b['place']??''}"),
          ShopText("Receipt ID: ${b['bill_no']} / $code",style:const TextStyle(fontSize:11)),
          const SizedBox(height:14),
          line(['Date received','Method','Received','$label paid'],fill:const Color(0xffdeedfc),bold:true),
          for(final r in rows)line([displayDate(r['date']),r['method'].toString(),cash(r['received']),cash(r['applied'])]),
          if(i==keys.length-1)line(['Total','',cash(widget.rows.fold<int>(0,(a,r)=>a+(r['received'] as int))),
            cash(widget.rows.fold<int>(0,(a,r)=>a+(r['applied'] as int)))],fill:const Color(0xffd5f4ea),bold:true),
          for(final r in rows)if(r['received']!=r['applied']||!widget.overall||r['ref']!='')...[
            const SizedBox(height:10),
            ShopText("${displayDate(r['date'])} · ${r['method']}${r['ref']==''?'':' · Ref ${r['ref']}'}",style:const TextStyle(fontWeight:FontWeight.bold)),
            if((r['cycles'] as List).isNotEmpty)ShopText("Cycle ${r['cycles'].join(', ')} · ${cash(r['applied'])}"),
            if(r['held']>0)ShopText("Received for ${r['person']} · ${cash(r['held'])}"),
            if(r['credit']>0)ShopText("Customer credit · ${cash(r['credit'])}"),
            if(r['other']>0)ShopText("Other bills · ${cash(r['other'])}"),
          ],
          if(i==keys.length-1)...[
            const SizedBox(height:18),
            Container(color:navy,padding:const EdgeInsets.all(12),child:ShopText(
              'Total ${label.toLowerCase()} paid to date   ${cash(widget.total)}\nCurrent balance   ${moneyLabel(widget.balance)}',
              style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:16))),
            const SizedBox(height:12),
            const ShopText('Thank you for your payment.',textAlign:TextAlign.center),
          ],
          ShopText('${i+1} / ${keys.length}',textAlign:TextAlign.right),
        ]))));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const ShopText('Payment receipt'),actions:[editNames(context,widget.bill)]),
    body:SingleChildScrollView(child:Column(children:[
      for(int i=0;i<keys.length;i++)Padding(padding:const EdgeInsets.all(8),
        child:FittedBox(fit:BoxFit.scaleDown,child:SizedBox(width:450,child:MediaQuery(
          data:MediaQuery.of(context).copyWith(textScaler:TextScaler.noScaling),child:LanguageScope(Output.receipt,child:page(i)))))),
    ])),
    bottomNavigationBar:SafeArea(child:busy?const LinearProgressIndicator():Wrap(
      alignment:WrapAlignment.spaceEvenly,children:[for(final action in ['Image','PDF','Print'])
        TextButton.icon(onPressed:()=>export(action),icon:Icon(action=='Print'?Icons.print:Icons.share),
          label:ShopText(action))])));
}

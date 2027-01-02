import '../../../core/shop_language.dart';
import '../../receipts.dart';
import 'custom_invoice.dart';
import '../../../core/widgets/entry_steps.dart';
import '../../../core/widgets/records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../../core/theme/glass_design.dart';
import '../../billing/domain/billing_calculator.dart';
import '../../billing/domain/history_corrections.dart';

double paidOn(Map<String,dynamic>b)=>historyRows(b['payments']).fold<double>(0,(v,p)=>v+((p['amount'] as num?)??0));
class CustomBillScreen extends ConsumerStatefulWidget{
 const CustomBillScreen({super.key,this.focusedBill,this.focusedData});
 final String? focusedBill;
 final Map<String,dynamic>? focusedData;
 @override ConsumerState<CustomBillScreen> createState()=>_CustomList();
}
class _CustomList extends ConsumerState<CustomBillScreen>{
 String query='';
 int filter=0;
 @override Widget build(BuildContext context){
 final state=ref.watch(customBillsProvider);
 final rows=state.asData?.value??[if(widget.focusedData!=null)widget.focusedData!];
 final id=widget.focusedBill;
 final selected=rows.where((b)=>'${b['bill_no']}'==id).firstOrNull;
 if(selected!=null)return details(context,selected);
 final matches=rows.where((b)=>"${b['name']} ${b['place']} ${b['mobile']} ${b['bill_no']}".toLowerCase().contains(query)&&(filter==0||(customBillTotal(b)>paidOn(b))==(filter==1))).toList();
 return Scaffold(appBar:AppBar(title:const ShopText('Custom shop bills')),
 floatingActionButton:id!=null?null:FloatingActionButton.extended(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const CustomBillFormScreen())),icon:const Icon(Icons.add),label:const ShopText('New custom bill')),
 body:state.hasError?Center(child:TextButton(onPressed:()=>ref.invalidate(customBillsProvider),child:const ShopText('Retry loading bills'))):state.isLoading?const Center(child:CircularProgressIndicator()):id!=null?const Center(child:ShopText('Bill unavailable')):Column(children:[
 RecordSearch(filter,(v)=>setState(()=>filter=v),(v)=>setState(()=>query=v)),
 Expanded(child:matches.isEmpty?const Center(child:ShopText('No matching custom bills')):ListView.builder(padding:const EdgeInsets.fromLTRB(12,0,12,100),itemCount:matches.length,itemBuilder:(_,i){
 final b=matches[i],balance=(customBillTotal(b)-paidOn(b)).clamp(0,double.infinity);
 return AccountRow("${b['name']??'Customer'}","#${b['bill_no']} · ${b['place']??''}",moneyLabel(balance),balance>0?'Due':'Settled',()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomBillScreen(focusedBill:"${b['bill_no']}",focusedData:b))),settled:balance<=0);
 }))
 ]));
 }
 Widget details(BuildContext context,Map<String,dynamic>b){
 final total=customBillTotal(b),paid=paidOn(b),due=(total-paid).clamp(0,double.infinity);
 final rent=calculateRent(billQuantities(b),parseBillWood(b),b);
 return Scaffold(appBar:AppBar(title:FittedBox(fit:BoxFit.scaleDown,child:ShopText("Custom bill #${b['bill_no']}")),actions:[
 DeleteRecordButton("custom bill #${b['bill_no']}",()async{
 final route=ModalRoute.of(context);
 await ref.read(billingRepositoryProvider).delete('customBills',"${b['bill_no']}");
 if(context.mounted&&route?.isCurrent==true)Navigator.pop(context);
 }),
 TextButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomInvoice(bill:b,paid:paid))),child:const ShopText('Invoice'))]),
 bottomNavigationBar:due<=0?null:SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:FilledButton.icon(onPressed:()=>_payment(context,ref,b),icon:const Icon(Icons.payments_outlined),label:const ShopText('Receive payment')))),
 body:ListView(padding:const EdgeInsets.all(16),children:[
 ShopText("${b['name']??'Customer'}",style:Theme.of(context).textTheme.titleLarge),
 ShopText("${b['mobile']??''} · ${b['place']??''}"),const SizedBox(height:16),
 MidnightBalance(label:due>0?'Balance due':'Settled',amount:moneyLabel(due),footer:Wrap(spacing:20,children:[
 ShopText('Total ${moneyLabel(total)}',style:const TextStyle(color:Colors.white)),
 ShopText('Paid ${moneyLabel(paid)}',style:const TextStyle(color:Colors.white))])),
 const SectionTitle('Items and charges'),
 for(final line in rent.materialLines)if(line['qty']!=0)DetailLine("${line['label']} · ${line['qty']} pcs",moneyLabel(line['amount'])),
 for(final line in rent.woodLines)if(line['pieces']!=0)DetailLine("${line['label']} · ${line['total_feet']} ft\n${line['text']}",moneyLabel(line['amount'])),
 const Divider(),
 for(final e in customCharges(b).entries)DetailLine(e.key,moneyLabel(e.value)),
 const SectionTitle('Payment history'),
 if(historyRows(b['payments']).isNotEmpty)OutlinedButton.icon(icon:const Icon(Icons.receipt_long),
   label:const ShopText('Overall payment receipt'),onPressed:()=>showReceipt(context,ref,b,due,custom:true)),
 if(historyRows(b['payments']).isEmpty)const ShopText('No payments yet'),
    ...historyRows(b['payments']).asMap().entries.map((e)=>ListTile(
      contentPadding:EdgeInsets.zero,
      onTap:()=>showReceipt(context,ref,b,due,index:e.key,custom:true),
      title:ShopText(moneyLabel((e.value['amount'] as num?)??0)),
      subtitle:ShopText('${displayDate(e.value['payment_date'])} · ${e.value['method']??'Cash'}\nView receipt'),
      trailing:Row(mainAxisSize:MainAxisSize.min,children:[
        IconButton(tooltip:'Edit payment',icon:const Icon(Icons.edit_outlined),onPressed:(){_editCustomPayment(context,ref,b,e.value,e.key);}),
        IconButton(tooltip:'Delete payment',icon:const Icon(Icons.delete_outline),onPressed:(){_deleteCustomPayment(context,ref,b,e.value,e.key);})
      ]),
    )),
  ]));
 }
}
Future<void> _payment(BuildContext context,WidgetRef ref,Map<String,dynamic>b) async {
  final amount=TextEditingController();
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const ShopText('Record custom bill payment'),content:TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(label:ShopText('Amount'))),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const ShopText('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const ShopText('Save'))]));
  final n=double.tryParse(amount.text);amount.dispose();
  if(ok!=true||n==null||n<=0)return;
  try {
    final repo=ref.read(billingRepositoryProvider),raw=await repo.get('customBills','${b['bill_no']}');
    if(raw==null)throw StateError('Bill not found');
    final list=historyRows(raw['payments'])..add({'payment_id':'pay-${DateTime.now().microsecondsSinceEpoch}','amount':moneyRound(n),'payment_date':DateTime.now().toIso8601String().substring(0,10),'method':'Cash','note':'','created_at':DateTime.now().toUtc().toIso8601String()});
    if(list.fold<double>(0,(v,x)=>v+(x['amount'] as num).toDouble())>customBillTotal(raw)+.001)throw StateError('Payment exceeds the remaining amount.');
    await repo.checkedWrite('customBills',raw,{...raw,'payments':list});
  }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Could not save payment: $e')));}
}
Future<void> _editCustomPayment(BuildContext context,WidgetRef ref,Map<String,dynamic>b,Map<String,dynamic>original,int originalIndex) async {
  final amount=TextEditingController(text:'${original['amount']??''}');
  final result=await showDialog<double>(context:context,builder:(c)=>AlertDialog(
    title:const ShopText('Edit payment'),content:TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(label:ShopText('Amount (₹)'))),
    actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const ShopText('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,double.tryParse(amount.text)),child:const ShopText('Save'))]));
  amount.dispose();if(result==null||result<=0)return;
  try {
    final repo=ref.read(billingRepositoryProvider),raw=await repo.get('customBills','${b['bill_no']}');
    if(raw==null)throw StateError('Bill not found');
    final list=historyRows(raw['payments']),index=historyIndex(list,original,originalIndex,'payment_id');
    if(index<0)throw StateError('Payment has changed; reopen the bill');
    final updated={...list[index],'amount':moneyRound(result),'updated_at':DateTime.now().toUtc().toIso8601String()};
    list[index]=updated;
    if(list.fold<double>(0,(v,x)=>v+(x['amount'] as num).toDouble())>customBillTotal(raw)+.001)throw StateError('Payment exceeds the remaining amount.');

    await repo.checkedWrite('customBills',raw,{...raw,'payments':list,'payment_audit':[...historyRows(raw['payment_audit']),{'action':'edit','before':original,'after':updated,'at':DateTime.now().toUtc().toIso8601String(),'by':ref.read(authRepositoryProvider).currentUser?.email}]});
  }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Could not edit payment: $e')));}
}
Future<void> _deleteCustomPayment(BuildContext context,WidgetRef ref,Map<String,dynamic>b,Map<String,dynamic>original,int originalIndex) async {
  final password=TextEditingController();
  final confirmed=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
    title:const ShopText('Delete payment?'),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[const ShopText('This removes the payment from the bill and recalculates the pending amount. Enter your login password to confirm.'),const SizedBox(height:16),TextField(controller:password,obscureText:true,decoration:const InputDecoration(label:ShopText('Login password')))]),
    actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const ShopText('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const ShopText('Delete'))]));
  final secret=password.text;password.dispose();if(confirmed!=true||secret.isEmpty)return;
  try {
    await ref.read(authRepositoryProvider).verifyPassword(secret);
    final repo=ref.read(billingRepositoryProvider),raw=await repo.get('customBills','${b['bill_no']}');
    if(raw==null)throw StateError('Bill not found');
    final list=historyRows(raw['payments']),index=historyIndex(list,original,originalIndex,'payment_id');
    if(index<0)throw StateError('Payment has changed; reopen the bill');
    final removed=list.removeAt(index);
    await repo.checkedWrite('customBills',raw,{...raw,'payments':list,'payment_audit':[...historyRows(raw['payment_audit']),{'action':'delete','before':removed,'at':DateTime.now().toUtc().toIso8601String(),'by':ref.read(authRepositoryProvider).currentUser?.email}]});
  }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Payment was not deleted: $e')));}
}

class CustomBillFormScreen extends ConsumerStatefulWidget{const CustomBillFormScreen({super.key});@override ConsumerState<CustomBillFormScreen> createState()=>_CustomBillFormScreenState();}
class _CustomBillFormScreenState extends ConsumerState<CustomBillFormScreen>{final c=<String,TextEditingController>{};bool saving=false;@override void initState(){super.initState();for(final k in ['name','mobile','place','transport_up_trips','transport_up_charge','transport_down_trips','transport_down_charge','loading_charge','unloading_charge',...materialCatalog.expand((s)=>[s.quantityField,s.rateField]),...woodCatalog.expand((s)=>[s.key,s.rateField])]){final spec=[...materialCatalog,...woodCatalog].where((s)=>s.rateField==k).firstOrNull;c[k]=TextEditingController(text:spec?.defaultRate.toString()??(k.endsWith('_qty')||k.endsWith('_trips')?'0':''));}}
@override void dispose(){for(final x in c.values)x.dispose();super.dispose();}
Widget field(String k,String label,{bool number=false})=>Padding(padding:const EdgeInsets.only(bottom:14),child:TextField(controller:c[k],keyboardType:k=='mobile'?TextInputType.phone:number?TextInputType.numberWithOptions(decimal:!k.endsWith('_trips')&&k!='trip_no'):TextInputType.text,decoration:InputDecoration(label:ShopText(label),isDense:true)));
Widget pair(String a,String x,String b,String y)=>Row(children:[Expanded(child:field(a,x,number:true)),const SizedBox(width:10),Expanded(child:field(b,y,number:b!='vehicle_no'))]);
@override Widget build(BuildContext context)=>EntrySteps(fields:c,saving:saving,save:save,
title:'custom bill',custom:true,details:[
const SectionTitle('Customer'),field('name','Customer name'),field('mobile','Mobile'),field('place','Place / site'),
const SectionTitle('Transport & handling'),
pair('transport_up_trips','Up trips','transport_up_charge','₹ per trip'),
pair('transport_down_trips','Down trips','transport_down_charge','₹ per trip'),
pair('loading_charge','Loading ₹','unloading_charge','Unloading ₹')
]);
Future<void> save()async{setState(()=>saving=true);try{final repo=ref.read(billingRepositoryProvider),rows=await repo.all('customBills');final nums=rows.map((b)=>int.tryParse('${b['bill_no']}'.replaceFirst(RegExp(r'^C'),''))??0).toList();var seq=(nums.isEmpty?0:nums.reduce((a,b)=>a>b?a:b))+1;final b=<String,dynamic>{'bill_no':'C$seq','name':c['name']!.text.trim(),'mobile':c['mobile']!.text.trim(),'place':c['place']!.text.trim(),'status':'custom','dashboard_visible':false,'payments':<Map<String,dynamic>>[],'return_history':<Map<String,dynamic>>[],'additional_history':<Map<String,dynamic>>[],'created_at':DateTime.now().toUtc().toIso8601String(),'created_by':ref.read(authRepositoryProvider).currentUser?.email??''};for(final s in materialCatalog){b[s.quantityField]=int.tryParse(c[s.quantityField]!.text)??0;b[s.rateField]=double.tryParse(c[s.rateField]!.text)??s.defaultRate;}for(final s in woodCatalog){b[s.key]=c[s.key]!.text.trim();b[s.rateField]=double.tryParse(c[s.rateField]!.text)??s.defaultRate;}for(final k in ['transport_up_trips','transport_down_trips'])b[k]=int.tryParse(c[k]!.text)??0;for(final k in ['transport_up_charge','transport_down_charge','loading_charge','unloading_charge'])b[k]=double.tryParse(c[k]!.text)??0;await repo.checkedWrite('customBills',null,b);if(mounted)Navigator.pop(context);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Could not save: $e')));}finally{if(mounted)setState(()=>saving=false);}}
}

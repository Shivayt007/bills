import '../../receipts.dart';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import '../data/receipt_import.dart';
import '../../customer_book.dart' show contactDigits,suggestedSplit;
import '../../billing/domain/bill_detail_view.dart';
import 'package:collection/collection.dart';
import 'dart:convert';
import '../../billing/presentation/bill_navigation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../../core/theme/app_theme.dart';
import '../../billing/domain/billing_calculator.dart';
import '../data/reminder_service.dart';

class NotificationsScreen extends ConsumerStatefulWidget{const NotificationsScreen({super.key});@override ConsumerState<NotificationsScreen> createState()=>_NotificationsScreenState();}
class _NotificationsScreenState extends ConsumerState<NotificationsScreen> with WidgetsBindingObserver {int tab=0;Map<String,List<Map<String,dynamic>>> groups={'pending':[],'today':[],'upcoming':[]};List<Map<String,dynamic>> history=[],payments=[];bool loading=true;
String status='Checking access';
Timer? timer;
bool reading=false;
@override void didChangeAppLifecycleState(AppLifecycleState state){
  if(state==AppLifecycleState.resumed)rescan();
}
void message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
Future<void> rescan({bool reconnect=false})async{
  try{
    await ReminderService.scan(reconnect:reconnect);
    await local();
  }catch(_){message('Unable to scan payments. Check notification access.');}
}
Future<void> statement()async{
  try{
    final pick=await FilePicker.pickFiles(type:FileType.custom,allowedExtensions:['csv'],withData:true);
    if(pick==null)return;
    final bytes=pick.files.single.bytes;
    if(bytes==null||bytes.length>2000000){message('Choose a CSV under 2 MB');return;}
    final prior=await ReminderService.receipts();
    final report=reconcile(utf8.decode(bytes),prior);
    if(!mounted)return;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Review statement'),
      content:SizedBox(width:420,child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('${report.rows.length} new credits · ${report.matched} known references · ${report.skipped} skipped. No bills will change.'),
        Flexible(child:ListView.builder(shrinkWrap:true,itemCount:report.rows.length,itemBuilder:(_,i){
          final r=report.rows[i];
          return ListTile(contentPadding:EdgeInsets.zero,title:Text(moneyLabel(r['amount'])),
            subtitle:Text("${r['text']} · ${r['reference']}${prior.any((p)=>possibleMatch(r,p))?' · Possible duplicate':''}"));
        })),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        if(report.rows.isNotEmpty)FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Add to inbox'))]));
    if(ok==true){
      final count=await ReminderService.insert(report.rows);
      await local();
      message('$count added for review');
    }
  }on FormatException catch(e){message(e.message);}catch(_){message('Could not import CSV. Check the file and try again.');}
}
Future<void> assign(Map<String,dynamic> p)async{
  if(p['warning']!=null){
    final proceed=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Possible duplicate'),content:Text("${p['warning']}\nCheck your bank history before recording another payment."),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
      FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Separate payment'))]));
    if(proceed!=true||!mounted)return;
  }
  await showDialog(context:context,builder:(_)=>_SplitReceiptDialog(item:p,onSaved:load));
}

@override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);timer=Timer.periodic(const Duration(seconds:5),(_){if(tab==3 && WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed)local();});ReminderService.incoming.addListener(local);load();}
@override void dispose(){ReminderService.incoming.removeListener(local);timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
Future<void> local()async{
 if(reading)return;
 reading=true;
 try{
   final items=await ReminderService.candidates();
   final state=await ReminderService.bridge.invokeMethod<String>('status')??'Unknown';
   if(mounted && (loading||status!=state||!const DeepCollectionEquality().equals(items,payments))){
     setState((){status=state;payments=items;loading=false;});
   }
 }catch(_){if(mounted)setState((){status='Storage unavailable';loading=false;});}
 finally{reading=false;}
}
Future<void> load()async{setState(()=>loading=true);try{await rescan();await ReminderService.refreshFromCloud();final results=await Future.wait([ReminderService.currentCategories(),ReminderService.history(),ReminderService.candidates()]);if(!mounted)return;setState((){groups=results[0] as Map<String,List<Map<String,dynamic>>>;history=results[1] as List<Map<String,dynamic>>;payments=results[2] as List<Map<String,dynamic>>;loading=false;});}catch(_){if(mounted)setState(()=>loading=false);}}
@override Widget build(BuildContext context){final overdue=(groups['pending']??[]).where((x)=>'${x['date']??''}'.compareTo(dateKey(DateTime.now().toUtc()))<0).toList();final tabs=['Overdue','Due today','Upcoming','Payments','History'];return Scaffold(appBar:AppBar(title:const Text('Notifications'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):RefreshIndicator(onRefresh:load,child:ListView(key:const PageStorageKey('alerts-scroll'),padding:const EdgeInsets.fromLTRB(16,4,16,25),children:[Card(color:AppColors.teal,child:Padding(padding:const EdgeInsets.all(18),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Overdue to collect',style:TextStyle(color:Colors.white70)),const SizedBox(height:4),Text(moneyLabel(overdue.fold<double>(0,(v,x)=>v+((x['balance'] as num?)?.toDouble()??0))),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:22))])),Column(crossAxisAlignment:CrossAxisAlignment.end,children:[Text('Due today ${groups['today']?.length??0}',style:const TextStyle(color:Colors.white)),Text('Upcoming ${groups['upcoming']?.length??0}',style:const TextStyle(color:Colors.white70))])]))),const SizedBox(height:12),SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:List.generate(tabs.length,(i)=>Padding(padding:const EdgeInsets.only(right:7),child:ChoiceChip(label:Text('${tabs[i]}${i==0?' (${overdue.length})':''}'),selected:tab==i,onSelected:(_)=>setState((){tab=i;if(i==3)unawaited(rescan());})))))),const SizedBox(height:12),if(tab<3)..._reminderCards(context,tab==0?overdue:tab==1?groups['today']??[]:groups['upcoming']??[]),if(tab==3)...[
  Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Payment detection · $status',style:Theme.of(context).textTheme.titleMedium),
    Text('${payments.length} to review · ${payments.where((x)=>x['warning']!=null).length} flagged'),
    Wrap(children:[
      TextButton(onPressed:()=>rescan(),child:const Text('Rescan')),
      TextButton(onPressed:()async{if(status=='Access required'){await ReminderService.requestPaymentPermission();}else{await rescan(reconnect:true);}},child:Text(status=='Access required'?'Enable access':'Reconnect')),
      TextButton(onPressed:statement,child:const Text('Import bank CSV')),
    ]),
    const Text('CSV columns: Date, Credit, Reference, Narration (optional).'),
  ]))),
  ..._paymentCards(context)],if(tab==4)..._historyCards()])));}
List<Widget> _reminderCards(BuildContext context,List<Map<String,dynamic>> rows)=>rows.isEmpty?[EmptyState(title:tab==0?'No overdue bills':tab==1?'Nothing due today':'No upcoming bills',description:tab==2?'No rental cycle begins in the next seven days.':'Bills with payment pending will appear here.',icon:Icons.notifications_none)]:rows.map((r)=>Card(margin:const EdgeInsets.only(bottom:9),child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(children:[Expanded(child:Text('${r['name']??'Customer'}',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:16))),Text(moneyLabel(r['balance']??0),style:TextStyle(fontWeight:FontWeight.w900,color:AppPalette.of(context).danger))]),Text('${r['isCustom']==true?'Custom':'Bill'} #${r['billNo']} · ${displayDate(r['date'])}'),if(tab==0)Text('${_daysLate('${r['date']??''}')} days late',style:TextStyle(color:AppPalette.of(context).danger,fontSize:12)),const SizedBox(height:10),ReminderActions(
 hasPhone:"${r['mobile']??''}".trim().isNotEmpty,
 call:()=>_call(r),message:()=>_whatsapp(context,r),
 view:()=>openBill(context,"${r['billNo']}",isCustom:r['isCustom']==true))])))).toList();
int _daysLate(String date){final d=parseBillingDate(date);if(d==null)return 0;final now=DateTime.now().toUtc();return (shopDay(now).difference(d).inDays).clamp(0,99999);}
void _call(Map<String,dynamic> r){final phone='${r['mobile']}'.replaceAll(RegExp(r'[^0-9+]'), '');launchUrl(Uri.parse('tel:$phone'));}
Future<void> _whatsapp(BuildContext context,Map<String,dynamic> row)async{final rawPhone='${row['mobile']}'.replaceAll(RegExp(r'\D'),'');final to=rawPhone.length==10?'91$rawPhone':rawPhone;final text='Hello ${row['name']??'Customer'},\n\n$businessName rental bill reminder.\n${row['isCustom']==true?'Custom bill':'Bill'} #${row['billNo']}\n${tab==2?'Upcoming cycle date':'Due date'}: ${displayDate(row['date'])}\n${tab==2?'Upcoming cycle rent':'Pending amount'}: ${moneyLabel(row['balance']??0)}\n\n${tab==2?'This is an advance reminder for your upcoming rental cycle.':'Please arrange payment. If you have already paid, please share the payment details so we can update your bill.'}\n\nThank you.\n$businessName\n$businessPhones';final ctrl=TextEditingController(text:text);final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Review WhatsApp reminder'),content:SizedBox(width:450,child:TextField(controller:ctrl,maxLines:10,decoration:InputDecoration(helperText:'To: +$to'))),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Open WhatsApp'))]));if(ok==true){final uri=Uri.https('wa.me','/$to',{'text':ctrl.text});if(!await launchUrl(uri,mode:LaunchMode.externalApplication)&&context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('WhatsApp could not be opened.')));}ctrl.dispose();}
List<Widget> _paymentCards(BuildContext context)=>payments.isEmpty?[const EmptyState(title:'No detected payments',description:'Supported credits will appear here.',icon:Icons.account_balance_wallet_outlined)]:payments.reversed.map((p)=>Card(
  child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text("${moneyLabel(p['amount'])} · ${p['source']}",style:Theme.of(context).textTheme.titleMedium),
    Text(DateTime.fromMillisecondsSinceEpoch(p['receivedAt'] as int).toString().substring(0,16)),
    Text("${p['text']}"),
    if(p['reference']!='')Text("Ref ${p['reference']}"),
    if(p['warning']!=null)Text(p['warning'],style:TextStyle(color:AppPalette.of(context).warning)),
    Wrap(children:[
      TextButton.icon(onPressed:()=>assign(p),icon:const Icon(Icons.call_split_outlined),label:const Text('Assign or split')),
      TextButton(onPressed:()async{
        final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Dismiss suggestion?'),content:const Text('This hides the suggestion without recording a payment.'),actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Dismiss'))]));
        if(ok==true)await ReminderService.dismiss(p['id']);
      },child:const Text('Dismiss')),
    ]),
  ])))) .toList();
List<Widget> _historyCards()=>history.isEmpty?[const EmptyState(title:'No notification history',description:'Delivered daily reminder notices are recorded on this phone.')]:history.reversed.map((x)=>Card(margin:const EdgeInsets.only(bottom:8),child:ListTile(leading:const Icon(Icons.history),title:Text('${x['name']??'Reminder'}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${displayDate(x['date'])} · ${x['text']??''}'),...((x['bills'] as List?)??const []).map((r)=>ViewBillButton(billNo:'${r['billNo']}',isCustom:r['isCustom']==true))])))).toList();
}

class _Allocation { _Allocation(this.store,this.bill,this.cycle);final String store;final Map<String,dynamic> bill;final Map<String,dynamic>? cycle;final amount=TextEditingController(); }
class _SplitReceiptDialog extends ConsumerStatefulWidget{const _SplitReceiptDialog({required this.item,required this.onSaved});final Map<String,dynamic> item;final VoidCallback onSaved;@override ConsumerState<_SplitReceiptDialog> createState()=>_SplitReceiptDialogState();}
class _SplitReceiptDialogState extends ConsumerState<_SplitReceiptDialog>{List<Map<String,dynamic>> bills=[];String? customer;bool credit=false,busy=false,loaded=false;
bool giving=false;
String recipient='',mobile='',reason='',due='';
final held=TextEditingController();
int get heldPaise=>giving && RegExp(r'^\d{1,9}(\.\d{0,2})?$').hasMatch(held.text.trim())?paise(double.tryParse(held.text)??0):0;
String get receivedDate {
  final t=widget.item['receivedAt'];
  if(t is! int)return dateKey(shopDay());
  if(widget.item['source']=='Statement')return DateTime.fromMillisecondsSinceEpoch(t).toString().substring(0,10);
  return dateKey(shopDay(DateTime.fromMillisecondsSinceEpoch(t,isUtc:true)));
}
void clearPayable(){
  giving=false;held.clear();recipient='';mobile='';reason='';due='';
}

@override void dispose(){held.dispose();for(final a in allocations){a.amount.dispose();}super.dispose();}
List<_Allocation> allocations=[];String? error;
@override void initState(){super.initState();loadBills().catchError((Object e){if(mounted)setState((){loaded=true;error='$e';});});}
Future<void> loadBills()async{final repo=ref.read(billingRepositoryProvider);final now=DateTime.now().toUtc();final today=shopDay(now);final [rawRental,rawCustom]=await Future.wait([repo.all('bills'),repo.all('customBills')]);final rows=<Map<String,dynamic>>[];for(final r in rawRental){final b=hydrateRentalBill(r,today:today);if(b['status']=='closed'||(b['pending'] as num)<=0)continue;rows.add({...b,'_store':'bills'});}for(final r in rawCustom){if(r['converted_to_professional']==true)continue;final total=customBillTotal(r),paid=((r['payments'] as List? ?? const []).fold<double>(0,(v,x)=>v+(((x as Map)['amount'] as num?)?.toDouble()??0)));if(total<=paid)continue;rows.add({...r,'pending':(total-paid).clamp(0,double.infinity),'_store':'customBills','cycles':<Map>[]});}if(!mounted)return;
final key=widget.item['manual_mobile'] as String?;
setState((){loaded=true;bills=rows.where((b)=>key==null||_phone(b)==key).toList();});
if(key!=null&&bills.isNotEmpty)chooseCustomer(key);}
String _phone(Map b)=>contactDigits(b['mobile']);
void chooseCustomer(String? key){setState((){clearPayable();credit=false;customer=key;for(final x in allocations)x.amount.dispose();allocations=[];final selected=bills.where((b)=>_phone(b)==key).toList();for(final b in selected){if(b['_store']=='customBills'){allocations.add(_Allocation('customBills',b,null));}else{for(final v in billCycleOverview(b).pendingCycles){
 allocations.add(_Allocation('bills',b,{...v.cycle,'total':v.pending}));}}}});}
void suggest(){
  final available=paise(widget.item['amount'])-heldPaise;
  if(available<0){setState(()=>error='Check payable amount');return;}
  final values=suggestedSplit(available,[
    for(final a in allocations)(key:"${a.store}:${a.bill['bill_no']}",due:((a.bill['pending'] as num)*100).round(),
      capacity:(((a.cycle?['total']??a.bill['pending']) as num)*100).round())
  ]);
  setState((){
    credit=false;
    error=null;
    for(var i=0;i<values.length;i++){allocations[i].amount.text=values[i]==0?'':(values[i]/100).toStringAsFixed(2);}
  });
}
double _amount(_Allocation a)=>double.tryParse(a.amount.text)??0;
@override Widget build(BuildContext context){final customers={for(final b in bills)if(_phone(b).isNotEmpty)_phone(b):'${b['name']??'Customer'} · ${_phone(b)}'};return AlertDialog(title:const Text('Allocate payment'),content:SizedBox(width:500,child:!loaded?const LinearProgressIndicator():bills.isEmpty?Text(error??'No unpaid bills available'):SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Received ${moneyLabel(widget.item['amount']??0)} · ${widget.item['source']??''} · ${displayDate(receivedDate)}'),const SizedBox(height:10),DropdownButtonFormField<String>(isExpanded:true,value:customer,decoration:const InputDecoration(labelText:'Customer'),items:customers.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value,overflow:TextOverflow.ellipsis))).toList(),onChanged:busy?null:chooseCustomer),if(customer!=null)...[
 TextButton.icon(onPressed:busy?null:suggest,icon:const Icon(Icons.auto_fix_high),label:const Text('Fill in listed order')),
 AnimatedBuilder(animation:Listenable.merge([for(final a in allocations)a.amount]),builder:(_,__){
 final left=(widget.item['amount'] as num)-heldPaise/100-allocations.fold<double>(0,(n,a)=>n+_amount(a));
 return Text(left.isFinite?'Unallocated ${moneyLabel(left)}':'Check amounts');
 }),const SizedBox(height:12),...allocations.map((a)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Row(children:[Expanded(child:Text(a.cycle==null?'Custom #${a.bill['bill_no']}':'Bill #${a.bill['bill_no']} · cycle #${a.cycle!['index']}\n${displayDate(a.cycle!['start_date'])}',style:const TextStyle(fontSize:12))),SizedBox(width:110,child:TextField(controller:a.amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(prefixText:'₹',hintText:'0.00',helperText:moneyLabel(a.cycle?['total']??a.bill['pending'])),onChanged:(_)=>setState((){})))]))),CheckboxListTile(contentPadding:EdgeInsets.zero,title:const Text('Payable to someone'),
 value:giving,onChanged:busy?null:(v)=>setState((){
   if(v==true){
     giving=true;
     final left=paise(widget.item['amount'])-allocations.fold<int>(0,(v,a)=>v+paise(_amount(a)));
     held.text=left>0?(left/100).toStringAsFixed(2):'';
   }else{clearPayable();}
 })),
 if(giving)...[
   TextField(controller:held,keyboardType:const TextInputType.numberWithOptions(decimal:true),
     decoration:const InputDecoration(labelText:'Amount to pass on ₹'),onChanged:(_)=>setState((){})),
   const SizedBox(height:12),
   TextField(decoration:const InputDecoration(labelText:'Recipient name'),onChanged:(s)=>recipient=s.trim()),
   const SizedBox(height:12),
   TextField(decoration:const InputDecoration(labelText:'Mobile (optional)'),keyboardType:TextInputType.phone,onChanged:(s)=>mobile=s.trim()),
   const SizedBox(height:12),
   TextField(decoration:const InputDecoration(labelText:'Reason'),onChanged:(s)=>reason=s.trim()),
   Wrap(children:[TextButton.icon(icon:const Icon(Icons.calendar_today_outlined),label:Text(due==''?'Due date (optional)':displayDate(due)),
    onPressed:()async{
      final d=await showDatePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime(2100),initialDate:DateTime.now());
      if(mounted&&d!=null)setState(()=>due=dateKey(d));
    }),if(due!='')IconButton(icon:const Icon(Icons.clear),onPressed:()=>setState(()=>due=''))]),
 ],
 CheckboxListTile(value:credit,onChanged:(v)=>setState(()=>credit=v??false),title:const Text('Keep unallocated amount as customer credit'),contentPadding:EdgeInsets.zero),Builder(builder:(context){final received=(widget.item['amount'] as num).toDouble();final sum=allocations.fold<double>(0,(v,a)=>v+_amount(a));return Text('Bills ${moneyLabel(sum)} · Payable ${moneyLabel(heldPaise/100)} · ${credit?'Credit':'Remaining'} ${moneyLabel(received-sum-heldPaise/100)}',style:const TextStyle(fontWeight:FontWeight.w800));})],if(error!=null)Padding(padding:const EdgeInsets.only(top:10),child:Text(error!,style:TextStyle(color:AppPalette.of(context).danger)))]))),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:busy||customer==null?null:save,child:Text(busy?'Saving…':'Confirm & save'))]);}
Future<void> save()async{try{setState(()=>error=null);final received=((widget.item['amount'] as num).toDouble()*100).round();var allocated=0;final byBill=<String,int>{};final values=<_Allocation,int>{};for(final a in allocations){
 final input=a.amount.text.trim();
 if(input.isNotEmpty&&(!RegExp(r'^(?:[0-9]+(?:[.][0-9]{0,2})?|[.][0-9]{1,2})$').hasMatch(input)||!_amount(a).isFinite))throw Exception('Enter a positive amount with up to two decimals.');
 final cents=((_amount(a)*100).round());if(cents<0)throw Exception('Enter valid amounts.');final capacity=a.cycle==null?((a.bill['pending'] as num).toDouble()*100).round():((a.cycle!['total'] as num).toDouble()*100).round();if(cents>capacity)throw Exception('An allocation exceeds that cycle balance.');if(cents>0){final id='${a.store}:${a.bill['bill_no']}';byBill[id]=(byBill[id]??0)+cents;values[a]=cents;allocated+=cents;}}for(final entry in byBill.entries){final bill=allocations.firstWhere((a)=>'${a.store}:${a.bill['bill_no']}'==entry.key).bill;if(entry.value>((bill['pending'] as num).toDouble()*100).round())throw Exception('Bill allocation exceeds pending balance.');}if(allocated>received)throw Exception('Allocated amount exceeds the detected receipt.');if(giving && (recipient.isEmpty||reason.isEmpty||!RegExp(r'^\d{1,9}(\.\d{1,2})?final repo=ref.read(billingRepositoryProvider),refId='${widget.item['reference']??''}',itemId='${widget.item['id']}';final receiptKey=refId.isNotEmpty?'payment_receipt:ref:${refId.toUpperCase().replaceAll(RegExp(r'\s+'),'')}':'payment_receipt:id:$itemId';final all=[...await repo.all('bills'),...await repo.all('customBills')];for(final b in all){for(final p in (b['payments'] as List? ?? const [])){if(p['detected_payment_id']==itemId||(refId.isNotEmpty&&p['transaction_reference']==refId))throw Exception('This transaction is already recorded.');}}final ops=<({String store,Map<String,dynamic> data,Map<String,dynamic>? before})>[];final groups=<String,List<_Allocation>>{};for(final a in values.keys){groups.putIfAbsent('${a.store}:${a.bill['bill_no']}',()=>[]).add(a);}final savedAllocations=<Map<String,dynamic>>[];for(final group in groups.entries){final sep=group.key.indexOf(':');final store=group.key.substring(0,sep),billNo=group.key.substring(sep+1);final raw=await repo.get(store,billNo);if(raw==null)throw Exception('A selected bill no longer exists.');final original=group.value.first.bill;).hasMatch(held.text.trim())||heldPaise<=0)){
 throw const FormatException('Enter the recipient, reason and a positive amount with up to two decimals.');
}
final amountHeld=heldPaise;
final remainder=splitCredit(received,allocated,amountHeld,credit);
final payable=giving?{'name':recipient,'mobile':mobile,'reason':reason,'due':due,'amount':amountHeld/100,'status':'pending'}:null;
setState(()=>busy=true);final repo=ref.read(billingRepositoryProvider),refId='${widget.item['reference']??''}',itemId='${widget.item['id']}';final receiptKey=refId.isNotEmpty?'payment_receipt:ref:${refId.toUpperCase().replaceAll(RegExp(r'\s+'),'')}':'payment_receipt:id:$itemId';final all=[...await repo.all('bills'),...await repo.all('customBills')];for(final b in all){for(final p in (b['payments'] as List? ?? const [])){if(p['detected_payment_id']==itemId||(refId.isNotEmpty&&p['transaction_reference']==refId))throw Exception('This transaction is already recorded.');}}final ops=<({String store,Map<String,dynamic> data,Map<String,dynamic>? before})>[];final groups=<String,List<_Allocation>>{};for(final a in values.keys){groups.putIfAbsent('${a.store}:${a.bill['bill_no']}',()=>[]).add(a);}final savedAllocations=<Map<String,dynamic>>[];for(final group in groups.entries){final sep=group.key.indexOf(':');final store=group.key.substring(0,sep),billNo=group.key.substring(sep+1);final raw=await repo.get(store,billNo);if(raw==null)throw Exception('A selected bill no longer exists.');final original=group.value.first.bill;
if(_phone(raw)!=customer||raw['status']=='closed'||!const DeepCollectionEquality().equals(raw['payments']??[],original['payments']??[]))throw StateError('Account changed. Reopen payment.');
if(store=='bills'){
 final current=hydrateRentalBill(raw,today:shopDay());
 if(!const DeepCollectionEquality().equals(current['cycles'],original['cycles']))throw StateError('Cycles changed. Reopen payment.');
}else if(customBillTotal(raw)!=customBillTotal(original)){throw StateError('Bill total changed. Reopen payment.');}
final payments=(raw['payments'] as List? ?? []).map((p)=>Map<String,dynamic>.from(p as Map)).toList();for(final a in group.value){final paymentId='pay-${DateTime.now().microsecondsSinceEpoch}-${savedAllocations.length}';final amount=values[a]!/100;final c=a.cycle;payments.add({'payment_id':paymentId,'receipt_key':receiptKey,'amount':amount,'payment_date':receivedDate,'method':widget.item['manual_mobile']==null?'UPI':widget.item['source'],'note':'Split receipt · ${widget.item['source']??'UPI'}','detected_payment_id':itemId,'transaction_reference':refId,'payment_source':widget.item['source']??'UPI',if(c!=null)'cycle_index':c['index'],if(c!=null)'cycle_start_date':c['start_date'],if(c!=null)'cycle_end_date':c['end_date'],'created_at':DateTime.now().toUtc().toIso8601String(),'created_by':ref.read(authRepositoryProvider).currentUser?.email??''});savedAllocations.add({'store':store,'bill_no':billNo,'cycle_index':c?['index'],'cycle_start_date':c?['start_date']??'','cycle_end_date':c?['end_date']??'','amount':amount,'payment_id':paymentId});}ops.add((store:store,before:raw,data:{...raw,'payments':payments,'updated_at':DateTime.now().toUtc().toIso8601String()}));}final customerMobile=customer??'';if(customerMobile.isNotEmpty){final existing=await repo.get('customers',customerMobile);final receipts=(existing?['payment_credit_receipts'] as List? ?? []).where((x)=>(x as Map)['receipt_key']!=receiptKey).map((x)=>Map<String,dynamic>.from(x as Map)).toList();if(remainder>0)receipts.add({'receipt_key':receiptKey,'amount':remainder/100,'created_at':DateTime.now().toUtc().toIso8601String()});final balance=receipts.fold<double>(0,(v,x)=>v+((x['amount'] as num).toDouble()));ops.add((store:'customers',before:existing,data:{...?existing,'mobile':customerMobile,'customer_id':existing?['customer_id']??'','name':existing?['name']??'','place':existing?['place']??'','created_at':existing?['created_at']??DateTime.now().toUtc().toIso8601String(),'payment_credit_receipts':receipts,'payment_credit_balance':balance}));}final item=Map<String,dynamic>.from(widget.item)..remove('text')..remove('warning');final receipt={'kind':'split_payment_receipt','receipt_key':receiptKey,'item':item,'payment_date':receivedDate,'amount':received/100,'allocations':savedAllocations,if(payable!=null)'payable':payable,'credit':remainder/100,'customerKey':'phone:$customerMobile','customer_mobile':customerMobile,'customer_name':bills.firstWhere((b)=>_phone(b)==customerMobile)['name']??'Customer','version':1,'status':'active','created_at':DateTime.now().toUtc().toIso8601String(),'updated_at':DateTime.now().toUtc().toIso8601String(),'audit':<Map>[]};ops.add((store:'settings',before:null,data:{'key':receiptKey,'value':receipt}));final alias='payment_receipt:id:$itemId';if(alias!=receiptKey)ops.add((store:'settings',before:null,data:{'key':alias,'value':{'kind':'split_receipt_alias','receipt_key':receiptKey}}));await repo.checkedBatch(ops);if(widget.item['manual_mobile']==null)await ReminderService.dismiss(itemId);if(mounted){Navigator.pop(context);widget.onSaved();}}catch(e){if(mounted)setState(()=>error='$e');}finally{if(mounted)setState(()=>busy=false);}}
}

Future<void> manualReceipt(BuildContext context,String mobile) async {
  String amount='',method='Cash';
  final saved=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
    title:const Text('Receive payment'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      Text(mobile),
      TextField(decoration:const InputDecoration(labelText:'Received ₹'),keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>amount=v.trim()),
      DropdownButtonFormField<String>(initialValue:method,items:[for(final m in ['Cash','UPI','Bank'])DropdownMenuItem(value:m,child:Text(m))],onChanged:(v)=>method=v??'Cash'),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
      FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Review split'))]));
  if(saved!=true||!context.mounted)return;
  final value=double.tryParse(amount);
  if(value==null||!value.isFinite||moneyRound(value)<=0){
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Enter a positive amount')));return;
  }
  await showDialog<void>(context:context,barrierDismissible:false,builder:(c)=>_SplitReceiptDialog(
    item:{'manual_mobile':mobile,'amount':moneyRound(value),'source':method,'id':'manual-${DateTime.now().microsecondsSinceEpoch}'},
    onSaved:(){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Receipt saved')));}));
}

class ReminderActions extends StatelessWidget{
 const ReminderActions({super.key,required this.hasPhone,required this.call,required this.message,required this.view});
 final bool hasPhone;
 final VoidCallback call,message,view;
 @override Widget build(BuildContext context){
   Widget content(IconData icon,String label)=>Column(mainAxisAlignment:MainAxisAlignment.center,children:[
     Icon(icon,size:19),const SizedBox(height:4),
     FittedBox(fit:BoxFit.scaleDown,child:Text(label,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)))]);
   final style=OutlinedButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:3));
   return SizedBox(height:60,child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     if(hasPhone)...[
       Expanded(child:OutlinedButton(onPressed:call,style:style,child:content(Icons.call_outlined,'Call'))),
       const SizedBox(width:6),
       Expanded(child:OutlinedButton(onPressed:message,style:style,child:content(Icons.chat_outlined,'WhatsApp'))),
       const SizedBox(width:6)],
     Expanded(child:FilledButton(onPressed:view,style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:3)),child:content(Icons.receipt_long_outlined,'View bill')))
   ]));
 }
}

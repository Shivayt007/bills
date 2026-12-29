import '../core/widgets/records.dart';
import '../core/theme/glass_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/providers.dart';
import '../core/widgets/common.dart';
import 'billing/domain/billing_calculator.dart';
import 'billing/presentation/bill_navigation.dart';
import 'inventory/presentation/customer_material_statement_screen.dart';
import 'notifications/presentation/notifications_screen.dart';

typedef RowData = Map<String,dynamic>;
final expensesProvider=StreamProvider((ref)=>ref.watch(billingRepositoryProvider).watch('expenses'));
String phone(Map row)=>'${row['mobile']??''}'.replaceAll(RegExp(r'\D'),'');
String accountKey(Map row)=>phone(row).isEmpty?'bill:${row['bill_no']}':phone(row);
double outstanding(List<RowData> bills)=>bills.fold<double>(0,(sum,b)=>sum+(b['pending'] as num));
Future<void> shareText(String text) async {
  await SharePlus.instance.share(ShareParams(text:text));
}

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});
  @override ConsumerState<CustomersScreen> createState()=>_Customers();
}
class _Customers extends ConsumerState<CustomersScreen>{
  String query=''; int filter=0;
  @override Widget build(BuildContext context){
    final state=ref.watch(billsProvider);
    final accounts=<String,List<RowData>>{};
    for(final b in ref.watch(hydratedBillsProvider)){
      accounts.putIfAbsent(accountKey(b),()=>[]).add(b);
    }
    final rows=accounts.entries.where((e)=>filter==0||(outstanding(e.value)>0)==(filter==1)).where((e)=>e.value.any((b)=>
      "${b['name']} ${b['mobile']} ${b['place']} ${b['bill_no']}".toLowerCase().contains(query))).toList()
      ..sort((a,b)=>outstanding(b.value).compareTo(outstanding(a.value)));
    return Scaffold(appBar:AppBar(title:const Text('Customers')),body:Column(children:[
      RecordSearch(filter,(v)=>setState(()=>filter=v),(v)=>setState(()=>query=v)),
      if(state.hasError) TextButton(onPressed:()=>ref.invalidate(billsProvider),child:const Text('Retry loading customers'))
      else if(state.isLoading) const LinearProgressIndicator()
      else if(rows.isEmpty) const Text('No matching rental customers')
      else Expanded(child:ListView.builder(padding:const EdgeInsets.symmetric(horizontal:12),itemCount:rows.length,
        itemBuilder:(context,i){
          final row=rows[i],b=row.value.first;
          final balance=outstanding(row.value),n=row.value.length;
          return AccountRow("${b['name']??'Customer'}","${b['mobile']??''}\n$n rental ${n==1?'bill':'bills'}",moneyLabel(balance),balance>0?'Due':'Settled',
            ()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Ledger(row.key))),settled:balance<=0);
        }))
    ]));
  }
}

class Ledger extends ConsumerWidget{
  const Ledger(this.id,{super.key});
  final String id;
  @override Widget build(BuildContext context,WidgetRef ref){
    final bills=ref.watch(hydratedBillsProvider).where((b)=>accountKey(b)==id).toList();
    if(bills.isEmpty)return Scaffold(appBar:AppBar(),body:const Center(child:Text('No rental bills available')));
    final first=bills.first,number=phone(first),due=outstanding(bills);
    final receipts=ref.watch(settingsProvider).asData?.value.map((r)=>r['value']).whereType<Map>()
      .where((r)=>r['kind']=='split_payment_receipt'&&number.isNotEmpty&&r['customer_mobile']==number).toList()??<Map>[];
    final summary=["S.A Traders · ${first['name']}","Rental balance ${moneyLabel(due)}",
      for(final b in bills)"#${b['bill_no']} · ${moneyLabel(b['pending'])} due"].join('\n');
    return Scaffold(appBar:AppBar(title:Text("${first['name']}"),actions:[
      IconButton(tooltip:'Share statement',icon:const Icon(Icons.share_outlined),onPressed:()=>shareText(summary))]),
      body:DefaultTabController(length:3,child:NestedScrollView(headerSliverBuilder:(_,__)=>[SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(16),child:Column(children:[
 MidnightBalance(label:'Rental balance',amount:moneyLabel(due),footer:Text('$number  ·  ${bills.length} ${bills.length==1?"bill":"bills"}',style:const TextStyle(color:Colors.white))),
 const SizedBox(height:18),
 Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
 if(number.isNotEmpty&&due>0) AccountAction(Icons.payments_outlined,'Receive payment',()=>manualReceipt(context,number)),
 if(number.length==10||number.length==12) AccountAction(Icons.chat_outlined,'WhatsApp',()async{
          final ok=await launchUrl(Uri.https('wa.me',number.length==10?'91$number':number,{'text':summary}),mode:LaunchMode.externalApplication);
          if(!ok&&context.mounted)await shareText(summary);
        }),
 AccountAction(Icons.inventory_2_outlined,'Materials',()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomerMaterialStatementScreen(customerBill:first))))
 ])])))],body:Column(children:[
 const TabBar(labelPadding:EdgeInsets.zero,tabs:[Tab(text:'Bills'),Tab(text:'Payments'),Tab(text:'Receipts')]),
 Expanded(child:TabBarView(children:[
 ListView(padding:EdgeInsets.zero,children:[for(final b in bills)AccountRow("#${b['bill_no']}","Paid ${moneyLabel(b['total_paid'])}",moneyLabel(b['pending']),"${b['status']??'open'}",()=>openBill(context,"${b['bill_no']}"),settled:b['pending']==0)]),
 ListView(padding:EdgeInsets.zero,children:[
 if(bills.every((b)=>(b['payments'] as List).isEmpty))const ListTile(title:Text('No payments yet')),
        for(final b in bills)for(final p in (b['payments'] as List).reversed)
          ListTile(title:Text("#${b['bill_no']} · ${moneyLabel(p['amount'])}"),
            subtitle:Text("${displayDate(p['payment_date']??p['date'])} · ${p['method']??''}")),
         ]),ListView(padding:EdgeInsets.zero,children:[if(receipts.isEmpty)const ListTile(title:Text('No split receipts yet')),
        for(final r in receipts)ListTile(title:Text(moneyLabel(r['amount'])),
          subtitle:Text(displayDate(r['payment_date'])),trailing:const Icon(Icons.share_outlined),
          onTap:()=>shareText(["S.A Traders · Original receipt","${r['customer_name']} · ${displayDate(r['payment_date'])}",
            "Received ${moneyLabel(r['amount'])}",for(final a in (r['allocations'] as List))
            "#${a['bill_no']} · Cycle ${a['cycle_index']??'—'} · ${moneyLabel(a['amount'])}",
            "Credit ${moneyLabel(r['credit']??0)}","${r['receipt_key']}"].join('\n')))
      ])]))]))));
  }
}

class CashBook extends ConsumerStatefulWidget{
  const CashBook({super.key});
  @override ConsumerState<CashBook> createState()=>_CashBook();
}
class _CashBook extends ConsumerState<CashBook>{
  DateTime day=shopDay();
  bool month=false,busy=false;
  Future<void> add()async{
    String note='',amount='';
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:Text('Expense · ${displayDate(dateKey(day))}'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(decoration:const InputDecoration(labelText:'Purpose'),onChanged:(v)=>note=v.trim()),
        TextField(decoration:const InputDecoration(labelText:'Amount ₹'),keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>amount=v.trim())])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
    if(!mounted||yes!=true)return;
    setState(()=>busy=true);
    try{
      final n=double.tryParse(amount);
      if(note.isEmpty||n==null||!n.isFinite||moneyRound(n)<=0)throw const FormatException('Enter a purpose and positive amount.');
      final repo=ref.read(billingRepositoryProvider);
      await repo.checkedWrite('expenses',null,{'id':repo.firestore.collection('expenses').doc().id,
        'date':dateKey(day),'amount':moneyRound(n),'note':note,'by':ref.read(authRepositoryProvider).currentUser?.email});
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final expenses=ref.watch(expensesProvider),rent=ref.watch(billsProvider),shop=ref.watch(customBillsProvider);
    final prefix=dateKey(day).substring(0,month?7:10);
    final rows=(expenses.asData?.value??<RowData>[]).where((e)=>"${e['date']}".startsWith(prefix));
    final spent=rows.fold<double>(0,(v,e)=>v+(e['amount'] as num));
    double collected=0;
    for(final b in [...?rent.asData?.value,...?shop.asData?.value]){
      for(final p in (b['payments'] as List? ?? [])){
        if("${p['payment_date']??p['date']}".startsWith(prefix))collected+=p['amount'] as num;
      }
    }
    return Scaffold(appBar:AppBar(title:const Text('Cash book')),body:ListView(padding:const EdgeInsets.all(16),children:[
      OutlinedButton(onPressed:()async{
        final picked=await showDatePicker(context:context,initialDate:day,firstDate:DateTime(2000),lastDate:shopDay());
        if(mounted&&picked!=null)setState(()=>day=picked);
      },child:Text(displayDate(dateKey(day)))),
      SwitchListTile(title:const Text('Whole month'),value:month,onChanged:(v)=>setState(()=>month=v)),
      if(expenses.hasError||rent.hasError||shop.hasError)const Text('Could not load the cash book.')
      else if(expenses.isLoading||rent.isLoading||shop.isLoading)const LinearProgressIndicator()
      else ...[
        const Text('Rental and custom payments only · excludes column boxes and deposits'),
        for(final e in {'Collections':collected,'Expenses':spent,'Net':collected-spent}.entries)
          ListTile(title:Text(e.key),subtitle:Text(moneyLabel(e.value),style:Theme.of(context).textTheme.titleLarge)),
        FilledButton(onPressed:busy?null:add,child:const Text('Add expense')),
        for(final r in rows)ListTile(title:Text("${r['note']}"),subtitle:Text("${displayDate(r['date'])} · ${moneyLabel(r['amount'])}"))
      ]
    ]));
  }
}

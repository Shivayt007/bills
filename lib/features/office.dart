import '../core/shop_language.dart';
import 'billing/domain/movements.dart';
import 'customer_book.dart';
import 'column_box/data/column_box_repository.dart';
import 'column_box/presentation/column_box_invoice_screen.dart';
import 'billing/presentation/bill_detail_screen.dart';
import '../core/constants.dart';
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
String phone(Map row)=>contactDigits(row['mobile']);
String accountKey(Map row)=>phone(row).isEmpty?"${row['kind']}:${row['bill_no']}":phone(row);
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
    final shop=ref.watch(customBillsProvider),box=ref.watch(columnBoxBillsProvider);
    final accounts=<String,List<RowData>>{};
    for(final b in ref.watch(bookProvider)){
      accounts.putIfAbsent(accountKey(b),()=>[]).add(b);
    }
    final rows=accounts.entries.where((e)=>filter==0||(outstanding(e.value)>0)==(filter==1)).where((e)=>e.value.any((b)=>
      "${b['name']} ${b['mobile']} ${b['place']} ${b['bill_no']}".toLowerCase().contains(query))).toList()
      ..sort((a,b)=>outstanding(b.value).compareTo(outstanding(a.value)));
    return Scaffold(appBar:AppBar(title:const ShopText('Customers')),body:Column(children:[
      RecordSearch(filter,(v)=>setState(()=>filter=v),(v)=>setState(()=>query=v)),
      if(state.hasError||shop.hasError||box.hasError) TextButton(onPressed:(){ref.invalidate(billsProvider);ref.invalidate(customBillsProvider);ref.invalidate(columnBoxBillsProvider); },child:const ShopText('Retry loading customers'))
      else if(state.isLoading||shop.isLoading||box.isLoading) const LinearProgressIndicator()
      else if(rows.isEmpty) const ShopText('No matching customers')
      else Expanded(child:ListView.builder(padding:const EdgeInsets.symmetric(horizontal:12),itemCount:rows.length,
        itemBuilder:(context,i){
          final row=rows[i],b=row.value.first;
          final balance=outstanding(row.value),n=row.value.length;
          return AccountRow("${b['name']??'Customer'}","${b['mobile']??''}\n$n ${n==1?'bill':'bills'}",moneyLabel(balance),balance>0?'Due':'Settled',
            ()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Ledger(row.key))),settled:balance<=0);
        }))
    ]));
  }
}

class Ledger extends ConsumerWidget{
  const Ledger(this.id,{super.key});
  final String id;
  @override Widget build(BuildContext context,WidgetRef ref){
    final bills=ref.watch(bookProvider).where((b)=>accountKey(b)==id).toList();
    if(bills.isEmpty)return Scaffold(appBar:AppBar(),body:const Center(child:ShopText('No bills available')));
    final first=bills.first,number=phone(first),due=outstanding(bills);
    final receipts=ref.watch(settingsProvider).asData?.value.map((r)=>r['value']).whereType<Map>()
      .where((r)=>r['kind']=='split_payment_receipt'&&number.isNotEmpty&&contactDigits(r['customer_mobile'])==number).toList()??<Map>[];
    final rentals=bills.where((b)=>b['kind']=='Rental').toList();
    final payments=paymentBook(bills);
    final held=heldDeposit(bills);
    final active=rentals.where((b)=>b['status']!='closed').toList();
    final collectible=bills.any((b)=>b['kind']!='Box'&&b['status']!='closed'&&b['pending']>0);
    final balanceLabel=bills.length==rentals.length?'Rental balance':'Total balance';
    LanguageUpdates.watch(context);
    final englishSummary=["S.A Traders · ${first['name']}","$balanceLabel ${moneyLabel(due)}",
      "Rental deposits held ${moneyLabel(held)}",
      for(final b in bills)"${b['kind']} #${b['bill_no']} · ${b['place']??''} · Total ${moneyLabel(b['total_due']??0)} · Paid ${moneyLabel(b['total_paid'])} · Due ${moneyLabel(b['pending'])}"].join('\n');
    final tamilSummary=["S.A Traders · ${billPerson(first,Output.reminder)}","இருப்பு ${moneyLabel(due)}","வைப்பு ${moneyLabel(held)}",for(final b in bills)"${b['kind']} #${b['bill_no']} · ${billPerson(b,Output.reminder,site:true)} · மொத்தம் ${moneyLabel(b['total_due']??0)} · செலுத்தியது ${moneyLabel(b['total_paid'])} · நிலுவை ${moneyLabel(b['pending'])}"].join('\n');
    final summary=bilingual(englishSummary,tamilSummary,languages.mode(Output.reminder),separator:'\n\n');
    void open(RowData b){
      if(b['kind']=='Box'){
        Navigator.push(context,MaterialPageRoute(builder:(_)=>ColumnBoxInvoiceScreen(billId:b['id'])));
      }else{openBill(context,"${b['bill_no']}",isCustom:b['kind']=='Shop');}
    }
    return Scaffold(appBar:AppBar(title:ShopText("${first['name']}"),actions:[
      if(number.isNotEmpty)IconButton(tooltip:'Call',icon:const Icon(Icons.call_outlined),onPressed:()=>launchUrl(Uri(scheme:'tel',path:number))),
      IconButton(tooltip:'Share statement',icon:const Icon(Icons.share_outlined),onPressed:()=>shareText(summary))]),
      body:DefaultTabController(length:4,child:NestedScrollView(headerSliverBuilder:(_,__)=>[SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(16),child:Column(children:[
 MidnightBalance(label:balanceLabel,amount:moneyLabel(due),footer:ShopText('$number  ·  ${bills.length} ${bills.length==1?"bill":"bills"}',style:const TextStyle(color:Colors.white))),
 DetailLine('Refundable advance held',moneyLabel(held)),
 const SizedBox(height:12),
 Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
 if(number.isNotEmpty&&collectible) AccountAction(Icons.payments_outlined,'Receive payment',()=>manualReceipt(context,number)),
 if(number.length==10||number.length==12) AccountAction(Icons.chat_outlined,'WhatsApp',()async{
          final ok=await launchUrl(Uri.https('wa.me',number.length==10?'91$number':number,{'text':summary}),mode:LaunchMode.externalApplication);
          if(!ok&&context.mounted)await shareText(summary);
        }),
 if(rentals.isNotEmpty)AccountAction(Icons.inventory_2_outlined,'Materials',()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomerMaterialStatementScreen(customerBill:rentals.first))))
 ])])))],body:Column(children:[
 const TabBar(isScrollable:true,tabAlignment:TabAlignment.start,labelPadding:EdgeInsets.symmetric(horizontal:12),tabs:[Tab(text:'Bills'),Tab(text:'Materials'),Tab(text:'Ledger'),Tab(text:'Receipts')]),
 Expanded(child:TabBarView(children:[
 ListView(padding:const EdgeInsets.all(12),children:[
 DetailLine('Total billed',moneyLabel(sumField(bills,'total_due'))),
 DetailLine('Payments & box advances',moneyLabel(sumField(bills,'total_paid'))),
 const SectionTitle('Open bills'),
 for(final b in bills.where((b)=>b['status']!='closed'))AccountRow("${b['kind']} #${b['bill_no']}","${b['place']??''}\nPaid ${moneyLabel(b['total_paid'])}",moneyLabel(b['pending']),b['pending']==0?'Settled':'Due',()=>open(b),settled:b['pending']==0),
 if(bills.any((b)=>b['status']=='closed'))ExpansionTile(title:const ShopText('Closed bills'),children:[
 for(final b in bills.where((b)=>b['status']=='closed'))AccountRow("${b['kind']} #${b['bill_no']}","${b['place']??''}\nPaid ${moneyLabel(b['total_paid'])}",moneyLabel(b['pending']),b['pending']==0?'Settled':'Due',()=>open(b),settled:b['pending']==0)]),
 ]),
 ListView(padding:const EdgeInsets.all(12),children:[
 const SectionTitle('With customer · pieces'),
 for(final s in [...materialCatalog,...woodCatalog])if(active.any((b)=>physical(b,s)!=0))
 DetailLine(s.label,active.fold<int>(0,(n,b)=>n+physical(b,s)).toString()),
 if(active.isEmpty)const ShopText('No open rentals'),
 if(active.isNotEmpty)const SectionTitle('Returns by bill'),
 for(final b in active)ListTile(contentPadding:EdgeInsets.zero,title:ShopText("Rental #${b['bill_no']}"),subtitle:ShopText([
 for(final spec in [...materialCatalog,...woodCatalog])if(physical(b,spec)!=0)"${spec.label} × ${physical(b,spec)}",
 ].join(' · ')),trailing:const Icon(Icons.assignment_return_outlined),
 onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>BillDetailScreen(billNo:"${b['bill_no']}",initialTab:2,initialReturn:true))))
 ]),
 ListView(padding:EdgeInsets.zero,children:[
 if(payments.isEmpty)const ListTile(title:ShopText('No payments yet')),
 for(final p in payments)ListTile(title:ShopText("${p['kind']} #${p['bill_no']} · ${moneyLabel(p['amount'])}"),
 subtitle:ShopText("${displayDate(p['payment_date'])} · ${p['method']??'Cash'}"),trailing:const Icon(Icons.share_outlined),
 onTap:()=>shareText(["S.A Traders · Payment receipt","${first['name']} · ${p['kind']} #${p['bill_no']}",
 "${displayDate(p['payment_date'])} · ${p['method']??'Cash'}","Received ${moneyLabel(p['amount'])}",if(p['cycle_index']!=null)"Cycle ${p['cycle_index']}",if(p['payment_id']!=null)"Ref ${p['payment_id']}"].join('\n'))),
 for(final b in bills.where((b)=>b['kind']=='Box'))ListTile(title:ShopText("${b['bill_no']} · ${moneyLabel(b['total_paid'])}"),subtitle:const ShopText('Box total including advance · no instalment dates'),onTap:()=>open(b)),
 const SectionTitle('Deposits'),
 DetailLine('Rental deposits held',moneyLabel(held)),
 const ShopText('Refundable deposits stay separate from rent. Record a refund at final settlement.'),
 for(final b in rentals)if(amountOf(b['advance_locked'])>0)ListTile(contentPadding:EdgeInsets.zero,
 title:ShopText("#${b['bill_no']} · ${moneyLabel(b['advance_locked'])}"),
 subtitle:ShopText(b['settlement']?['deposit_refunded']!=null?"Refunded ${moneyLabel(b['settlement']['deposit_refunded'])} · ${displayDate(b['settlement']['date'])}":b['status']=='closed'?'Closed · verify refund':'Held'),
 trailing:const Icon(Icons.chevron_right),onTap:()=>open(b)),
 for(final b in bills.where((b)=>b['kind']!='Rental'))DetailLine("${b['bill_no']} · ${b['kind']=='Shop'?'Advance billed':'Advance paid'}",moneyLabel(b['boxAdvance']??customCharges(b)['Advance (one rent)']!))
 ]),
 ListView(padding:EdgeInsets.zero,children:[if(receipts.isEmpty)const ListTile(title:ShopText('No split receipts yet')),
        for(final r in receipts)ListTile(title:ShopText(moneyLabel(r['amount'])),
          subtitle:ShopText(displayDate(r['payment_date'])),trailing:const Icon(Icons.share_outlined),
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
      title:ShopText('Expense · ${displayDate(dateKey(day))}'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(decoration:const InputDecoration(label:ShopText('Purpose')),onChanged:(v)=>note=v.trim()),
        TextField(decoration:const InputDecoration(label:ShopText('Amount ₹')),keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>amount=v.trim())])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const ShopText('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const ShopText('Save'))]));
    if(!mounted||yes!=true)return;
    setState(()=>busy=true);
    try{
      final n=double.tryParse(amount);
      if(note.isEmpty||n==null||!n.isFinite||moneyRound(n)<=0)throw const FormatException('Enter a purpose and positive amount.');
      final repo=ref.read(billingRepositoryProvider);
      await repo.checkedWrite('expenses',null,{'id':repo.firestore.collection('expenses').doc().id,
        'date':dateKey(day),'amount':moneyRound(n),'note':note,'by':ref.read(authRepositoryProvider).currentUser?.email});
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('$e')));}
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
    return Scaffold(appBar:AppBar(title:const ShopText('Cash book')),body:ListView(padding:const EdgeInsets.all(16),children:[
      OutlinedButton(onPressed:()async{
        final picked=await showDatePicker(context:context,initialDate:day,firstDate:DateTime(2000),lastDate:shopDay());
        if(mounted&&picked!=null)setState(()=>day=picked);
      },child:ShopText(displayDate(dateKey(day)))),
      SwitchListTile(title:const ShopText('Whole month'),value:month,onChanged:(v)=>setState(()=>month=v)),
      if(expenses.hasError||rent.hasError||shop.hasError)const ShopText('Could not load the cash book.')
      else if(expenses.isLoading||rent.isLoading||shop.isLoading)const LinearProgressIndicator()
      else ...[
        const ShopText('Rental and custom payments only · excludes column boxes and deposits'),
        for(final e in {'Collections':collected,'Expenses':spent,'Net':collected-spent}.entries)
          ListTile(title:ShopText(e.key),subtitle:ShopText(moneyLabel(e.value),style:Theme.of(context).textTheme.titleLarge)),
        FilledButton(onPressed:busy?null:add,child:const ShopText('Add expense')),
        for(final r in rows)ListTile(title:ShopText("${r['note']}"),subtitle:ShopText("${displayDate(r['date'])} · ${moneyLabel(r['amount'])}"))
      ]
    ]));
  }
}

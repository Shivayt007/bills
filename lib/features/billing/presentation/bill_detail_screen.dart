import '../../receipts.dart';
import '../domain/movements.dart';
import '../../../core/theme/glass_design.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../domain/billing_calculator.dart';
import '../domain/bill_detail_view.dart';
import '../../invoice/presentation/invoice_screen.dart';
import 'bill_entry_sheets.dart';
import 'bill_form_screen.dart';
import '../domain/history_corrections.dart';
import '../domain/grouped_returns.dart';
import '../domain/return_service.dart';
import '../../inventory/domain/material_holdings.dart';
import '../../inventory/presentation/customer_material_statement_screen.dart';

final billDetailProvider = FutureProvider.autoDispose.family<Map<String,dynamic>?, String>((ref, id) => ref.watch(billingRepositoryProvider).get('bills', id));

class BillDetailScreen extends ConsumerStatefulWidget {
  const BillDetailScreen({super.key, required this.billNo,this.initialTab=0,this.initialReturn});
  final bool? initialReturn;
  final int initialTab;
  final String billNo;
  @override ConsumerState<BillDetailScreen> createState() => _BillDetailScreenState();
}
class _BillDetailScreenState extends ConsumerState<BillDetailScreen> {
  bool opened=false;
  String _money(num value)=>NumberFormat.currency(locale:'en_IN',symbol:'₹',decimalDigits:value%1==0?0:2).format(value);
  String get billNo => widget.billNo;
  static const navy = Color(0xff061d3b), emerald = Color(0xff009f65);
  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(billsProvider).asData?.value;
    final cached = rows?.where((item) => '${item['bill_no']}' == billNo).firstOrNull;
    final fetched = ref.watch(billDetailProvider(billNo));
    final raw = cached ?? fetched.asData?.value;
    if (raw == null) return Scaffold(
      appBar: AppBar(title: Text('Bill #$billNo')),
      body: Center(child: fetched.isLoading ? const LoadingCards() :
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(fetched.hasError ? 'Could not load bill' : 'Bill not found'),
          TextButton(onPressed: () => ref.invalidate(billDetailProvider(billNo)),
            child: const Text('Retry')),
        ])));
    final now = DateTime.now().toUtc();
    final b = hydrateRentalBill(raw, today: shopDay(now));
    if(!opened&&widget.initialReturn!=null&&b['settlement']==null&&b['status']!='closed'){
      opened=true;
      WidgetsBinding.instance.addPostFrameCallback((_){
        if(mounted&&ModalRoute.of(context)?.isCurrent==true){
          _materialChange(context,ref,b,isReturn:widget.initialReturn!);
        }
      });
    }
    final cycles = (b['cycles'] as List).cast<Map>();
    final payments = (b['payments'] as List).cast<Map>();
    final active = cycles.lastOrNull;
    final overview = billCycleOverview(b);
    final statement=RentalStatement(b,cycles.length);
    final pendingCycles = overview.pendingCycles;
    final customerBills = materialHoldings([
      ...ref.watch(hydratedBillsProvider),
      if (rows == null || !rows.any((item) => '${item['bill_no']}' == billNo)) b,
    ]).where((row) => sameRentalCustomer(row.bill, b)).toList();
    final customerPending = moneyRound(customerBills.fold<double>(0,
      (sum,row) => sum + ((row.bill['pending'] as num?)?.toDouble() ?? 0)));
    final materialEvents = <({Map entry, bool isReturn, int index})>[
      for (var i=0; i<(b['return_history'] as List).length; i++)
        (entry:(b['return_history'] as List)[i] as Map,isReturn:true,index:i),
      for (var i=0; i<(b['additional_history'] as List).length; i++)
        (entry:(b['additional_history'] as List)[i] as Map,isReturn:false,index:i),
    ]..sort((a,z)=>'${z.entry['date']??''}'.compareTo('${a.entry['date']??''}'));
    final p = AppPalette.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('Bill #$billNo'), actions: [
        TextButton(onPressed: () => _invoice(context,b),
          child: const Text('Invoice')),
        PopupMenuButton<String>(tooltip:'Bill options',onSelected:(choice) async {
          if(choice=='edit') {
            final updated=await Navigator.push<bool>(context,MaterialPageRoute(
              builder:(_)=>BillFormScreen(initialBill:raw)));
            if(updated==true) ref.invalidate(billDetailProvider(billNo));
          } else if(choice=='close') {
            await _close(context,ref,b);
          } else if(choice=='delete') {
            await _deleteBill(context,ref);
          }
        },itemBuilder:(_)=>[
          if(b['settlement']==null) const PopupMenuItem(value:'edit',child:Text('Edit bill')),
          if(b['status']!='closed') const PopupMenuItem(value:'close',child:Text('Close bill')),
          const PopupMenuItem(value:'delete',child:Text('Delete bill')),
        ]),
      ]),

      body: SafeArea(top: false, child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: DefaultTabController(length: 4,initialIndex:widget.initialTab, child: Column(children: [
          Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:6),
            child:GlassCard(padding:const EdgeInsets.all(12),child:Row(children:[
              Icon(Icons.person_outline,color:p.accent),
              const SizedBox(width:12),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text("${b['name']??'Customer'}",maxLines:1,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.titleMedium),
                if('${b['place']??''}'.isNotEmpty)Text('${b['place']}',maxLines:1,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.bodySmall),
                if ('${b['mobile']??''}'.trim().isNotEmpty) Text('${b['mobile']}',style:Theme.of(context).textTheme.bodySmall),
              ])),
              Text(b['status']=='closed'?'Closed':'Open',style:TextStyle(color:b['status']=='closed'?p.muted:p.positive,fontWeight:FontWeight.bold)),
            ]))),
          TabBar(
            labelPadding: EdgeInsets.symmetric(horizontal: 3),
            indicatorSize: TabBarIndicatorSize.tab,
            tabs: [
              for (final label in ['Summary', 'Cycles', 'Materials', 'Payments'])
                Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label))),
            ],
          ),
          Expanded(child: TabBarView(children: [
            _section('summary', [
              MidnightBalance(label:'Amount due',amount:_money(b['pending'])),
              const SizedBox(height:12),
              GlassCard(padding:const EdgeInsets.all(14),child:Column(children:[
                Row(children:[
                  for(final entry in {'Total':b['total_due'],'Paid':b['total_paid'],'Due':b['pending']}.entries)
                    Expanded(child:Column(children:[
                      Text(entry.key,style:Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height:5),
                      FittedBox(fit:BoxFit.scaleDown,child:Text(_money(entry.value),
                        style:TextStyle(fontWeight:FontWeight.w800,fontSize:18,color:entry.key=='Paid'?p.positive:p.ink)))
                    ])),
                ]),
                if(b['total_due']>0)...[
                  const SizedBox(height:14),
                  LinearProgressIndicator(value:((b['total_paid'] as num)/(b['total_due'] as num)).clamp(0.0,1.0).toDouble(),
                    semanticsLabel:'Share paid',minHeight:7,borderRadius:BorderRadius.circular(8),backgroundColor:p.border),
                ],
              ])),
              const SizedBox(height:12),
              if(statement.previous>0)...[
                GlassCard(child:ExpansionTile(key:PageStorageKey('$billNo-prior'),
                  tilePadding:EdgeInsets.zero,
                  title:Text('Previous due · ${_money(statement.previous)}',style:TextStyle(color:p.warning)),
                  subtitle:Text('Current due · ${_money(statement.current)}'),
                  children:[for(final item in statement.earlier.entries)
                    _pair('Cycle #${item.key}',_money(item.value)),
                    if(statement.adjustment!=0)_pair('Adjustment',_money(statement.adjustment))])),
                const SizedBox(height:12),
              ],
              _designCard('Rental summary',Icons.calendar_month_outlined,[
                if(active!=null)...[
                  _pair('Cycle', "#${active['index']} · ${b['cycle_days']??30} days"),
                  Text("${displayDate(active['start_date'])} – ${displayDate(active['end_date'])}"),
                ],
                _pair(b['settlement']==null?'Deposit':'Refunded',_money(b['advance_locked']??0)),
                const Divider(),
                Text(cycles.isEmpty?'No rental cycles yet':pendingCycles.isEmpty?'All started cycles paid':
                  "${pendingCycles.length} pending · Oldest #${pendingCycles.first.index} · ${_money(pendingCycles.first.pending)}",
                  style:TextStyle(color:pendingCycles.isEmpty?p.positive:p.warning)),
              ]),
              const SizedBox(height:12),
              _designCard('Customer account',Icons.people_outline,[
                Text('${customerBills.length} open bills · ${_money(customerPending)} combined pending',
                  style:Theme.of(context).textTheme.titleMedium),
                ExpansionTile(key:PageStorageKey('$billNo-customer'),tilePadding:EdgeInsets.zero,
                  title:const Text('View customer bills'),children:[
                    for(final row in customerBills) ListTile(
                      contentPadding:EdgeInsets.zero,
                      title:Text('Bill #${row.billNo} · ${_money((row.bill['pending'] as num?)??0)} pending'),
                      subtitle:Text('${displayDate(row.bill['start_date'])} · ${row.bill['place']??'—'}'),
                      trailing:row.billNo==billNo ? const Text('Current') :
                        const Icon(Icons.chevron_right),
                      onTap:row.billNo==billNo ? null : ()=>Navigator.push(context,
                        MaterialPageRoute(builder:(_)=>BillDetailScreen(billNo:row.billNo)))),
                  ]),
              ]),
            ]),
            _section('cycles', [
              _designCard('Rental cycles',Icons.calendar_month_outlined,[
                if (cycles.isEmpty) const Text('No rental cycles yet')
                else ...overview.cycles.map((view)=>_cycle(view,b,cycles)),
                if(b['status']!='closed') Padding(padding:const EdgeInsets.only(top:12),
                  child:OutlinedButton.icon(onPressed:()=>_invoice(context,b,cycles.length+1),
                    icon:const Icon(Icons.calendar_today_outlined),
                    label:const Text('Next cycle invoice'))),
              ]),
            ]),
            _section('materials', [
              _holdings(b),
              ExpansionTile(key:PageStorageKey('$billNo-movement'),title:const Text('Material history'),leading:const Icon(Icons.history),children:[
                if(materialEvents.isEmpty) const Text('No returns or additions recorded')
                else ...materialEvents.map((event)=>_historyCard(context,ref,b,event.entry,
                  isReturn:event.isReturn,originalIndex:event.index)),
              ]),
              OutlinedButton.icon(icon:const Icon(Icons.local_shipping_outlined),
                onPressed:()=>_shareMovement(b,false,b['start_date'],[
                  for(final item in materialCatalog)if(billQuantities(b)[item.key]!>0)
                    '${item.label}: ${billQuantities(b)[item.key]}',
                  for(final item in woodCatalog)if(parseWoodSizes(b[item.key]).isNotEmpty)
                    '${item.label}: ${woodToText(parseWoodSizes(b[item.key]))}',
                ]),label:const Text('Share initial issue slip')),
              const SizedBox(height:14),
              _designCard('Current cycle rent',Icons.layers_outlined,[
                Text(active == null ? 'No active cycle' :
                  '${displayDate(active['start_date'])} – ${displayDate(active['end_date'])}  ·  Cycle ${active['index']}',
                  style:Theme.of(context).textTheme.bodySmall),
                const SizedBox(height:12),
                if (active != null) ..._rentRows(b,active),
              ]),
              const SizedBox(height:14),
            ]),
            _section('payments', [
              if(historyRows(b['payment_audit']).isNotEmpty)
                ExpansionTile(key:PageStorageKey('$billNo-corrections'),title:const Text('Payment corrections'),leading:const Icon(Icons.history),
                  children:[for(final event in historyRows(b['payment_audit']).reversed)
                    ListTile(title:Text("${event['action']} · ${_money(event['before']?['amount']??event['payment']?['amount']??0)}${event['after']==null?'':' → ${_money(event['after']['amount']??0)}'}"),
                      subtitle:Text("${event['at']??event['deleted_at']??''} · ${event['by']??event['deleted_by']??''}"))]),


                if(overview.unallocatedCredit>0) Padding(
                  padding:const EdgeInsets.only(top:10),
                  child:Text('${_money(overview.unallocatedCredit)} in payments could not be assigned to a cycle. Review payment history.',
                    style:TextStyle(color:p.warning,fontWeight:FontWeight.w700))),
              const SizedBox(height:14),
              _designCard('Payment history',Icons.account_balance_wallet_outlined,[
                if(payments.isNotEmpty)OutlinedButton.icon(icon:const Icon(Icons.receipt_long),
                  label:const Text('Overall payment receipt'),onPressed:()=>showReceipt(context,ref,b,b['pending'])),
                if (payments.isEmpty) const Text('No payments recorded')
                else ...payments.asMap().entries.toList().reversed.map((item) {
                  final payment=item.value;
                  return ListTile(contentPadding:EdgeInsets.zero,
                    onTap:()=>showReceipt(context,ref,b,b['pending'],index:item.key),
                    title:Text(_money(payment['amount'] as num? ?? 0),
                      style:TextStyle(color:p.positive,fontWeight:FontWeight.w800)),
                    subtitle:Text('${displayDate(payment['payment_date']??payment['date'])} · ${payment['method']??'Cash'}\nView receipt'),
                    trailing:b['settlement']!=null?null:Row(mainAxisSize:MainAxisSize.min,children:[
                      IconButton(tooltip:'Edit payment',onPressed:()=>_editPayment(context,ref,payment,item.key),
                        icon:const Icon(Icons.edit_outlined)),
                      IconButton(tooltip:'Delete payment',onPressed:()=>_deletePayment(context,ref,payment,item.key),
                        icon:Icon(Icons.delete_outline,color:p.danger)),
                ]));
            }),
          ]),
            ]),
          ])),
          if(b['settlement']==null) Padding(padding:const EdgeInsets.fromLTRB(12,8,12,10),
            child:Row(children:[
              Expanded(flex:4,child:FilledButton(
                style:FilledButton.styleFrom(padding:EdgeInsets.zero),
                onPressed:()=>_recordPayment(context,ref,b,cycles,selectedCycle:pendingCycles.firstOrNull?.cycle),
                child:const FittedBox(fit:BoxFit.scaleDown,child:Text('Receive payment')))),
              for(final back in [false,true])...[
                const SizedBox(width:6),
                Expanded(flex:3,child:OutlinedButton(
                  style:OutlinedButton.styleFrom(padding:EdgeInsets.zero),
                  onPressed:()=>_materialChange(context,ref,b,isReturn:back),
                  child:FittedBox(fit:BoxFit.scaleDown,child:Text(back?'Return items':'Issue items'))))
              ]
            ])),
        ])),
      ))),
    );
  }

  Widget _section(String name, List<Widget> children) => ListView(
    key: PageStorageKey('bill-$billNo-$name'),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
    children: children,
  );

  Widget _designCard(String title, IconData icon, List<Widget> children) {
    final p=AppPalette.of(context);
    return Card(child:Padding(padding:const EdgeInsets.all(18),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Container(padding:const EdgeInsets.all(6),decoration:BoxDecoration(color:sectionTint(title,context),borderRadius:BorderRadius.circular(12)),child:Row(children:[Container(padding:const EdgeInsets.all(9),
          decoration:BoxDecoration(color:p.subtle,borderRadius:BorderRadius.circular(12)),
          child:Icon(icon,color:p.accent)),const SizedBox(width:12),
          Expanded(child:Text(title,style:Theme.of(context).textTheme.titleMedium))])),
        const SizedBox(height:14),...children,
      ])));
  }
  Widget _pair(String label,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),
    child:Row(children:[SizedBox(width:76,child:Text(label,
      style:TextStyle(color:AppPalette.of(context).muted))),
      Expanded(child:Text(value,style:const TextStyle(fontWeight:FontWeight.w700)))]));

  List<Widget> _rentRows(Map<String,dynamic> bill, Map cycle) {
    final woods=Map<String,Map<String,int>>.from((cycle['snapshot_wood'] as Map).map(
      (key,value)=>MapEntry('$key',Map<String,int>.from(value as Map))));
    final rent=calculateRent(Map<String,int>.from(cycle['snapshot_qty'] as Map),woods,bill);
    final lines=rent.materialLines.where((line)=>(line['qty'] as num)>0).toList();
    return [
      Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:9),
        decoration:BoxDecoration(color:AppPalette.of(context).subtle,
          borderRadius:BorderRadius.circular(9)),
        child:const Row(children:[Expanded(flex:3,child:Text('MATERIAL')),
          Expanded(child:Text('QTY')),Text('AMOUNT')])),
      ...lines.map((line)=>Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:9),
        child:Row(children:[Expanded(flex:3,child:Text('${line['label']}',
          style:const TextStyle(fontWeight:FontWeight.w600))),
          Expanded(child:Text('${line['qty']}')),
          Text(_money(line['amount'] as num))]))),
      if (lines.isEmpty && !woods.values.any((sizes)=>sizes.values.any((count)=>count>0)))
        const Padding(padding:EdgeInsets.all(12),child:Text('No materials in this cycle')),
      Divider(color:AppPalette.of(context).border),
      _totalLine('Materials total',rent.materialTotal),
      if (woods.values.any((sizes)=>sizes.values.any((count)=>count>0))) ...[
        const SizedBox(height:16),
        Text('WOOD MATERIALS',style:TextStyle(fontSize:12,fontWeight:FontWeight.w800,
          color:AppPalette.of(context).muted)),
        const SizedBox(height:8),
        _woodTable(woods,rent),
        const SizedBox(height:10),
        _totalLine('Wood total',rent.woodTotal),
      ],
      if ((cycle['transport'] as num? ?? 0)>0) _totalLine('Transport & handling',cycle['transport'] as num),
      Container(margin:const EdgeInsets.only(top:10),padding:const EdgeInsets.all(12),
        decoration:BoxDecoration(color:AppPalette.of(context).subtle,
          borderRadius:BorderRadius.circular(12)),
        child:_totalLine('Cycle rent',cycle['total'] as num,bold:true)),
    ];
  }
  Widget _woodTable(Map<String,Map<String,int>> woods,RentBreakdown rent) {
    final p=AppPalette.of(context);
    final columns=woodCatalog.map((spec) {
      final entries=(woods[spec.key]??const <String,int>{}).entries
        .where((entry)=>entry.value>0).toList()
        ..sort((a,b)=>(double.tryParse(a.key)??0).compareTo(double.tryParse(b.key)??0));
      final line=rent.woodLines.firstWhere((row)=>row['key']==spec.key);
      return (label:spec.label,entries:entries,feet:line['total_feet'] as num,
        amount:line['amount'] as num);
    }).toList();
    final count=columns.map((column)=>column.entries.length).fold<int>(0,(a,b)=>a>b?a:b);
    Widget cell(String value,{bool bold=false,Color? color})=>Padding(
      padding:const EdgeInsets.symmetric(horizontal:2,vertical:7),
      child:FittedBox(fit:BoxFit.scaleDown,child:Text(value,textAlign:TextAlign.center,
        style:TextStyle(fontSize:11,fontWeight:bold?FontWeight.w800:FontWeight.w500,
          color:color??p.ink))));
    Widget row(List<Widget> cells,{Color? background})=>Container(
      color:background,child:Row(children:[for(final item in cells) Expanded(child:item)]));
    return ClipRRect(borderRadius:BorderRadius.circular(10),child:Container(
      decoration:BoxDecoration(border:Border.all(color:p.border)),
      child:Column(children:[
        row([for(final column in columns) cell(column.label.toUpperCase(),bold:true)],
          background:p.subtle),
        for(var i=0;i<count;i++) row([for(final column in columns)
          cell(i<column.entries.length
            ? '${column.entries[i].key}×${column.entries[i].value}' : '')]),
        row([for(final column in columns) Column(children:[
          cell('${column.feet} ft',bold:true),
          cell(_money(column.amount),bold:true),
        ])],background:p.subtle),
      ])));
  }
  Widget _totalLine(String label,num amount,{bool bold=false})=>Row(children:[
    Expanded(child:Text(label,style:TextStyle(fontWeight:bold?FontWeight.w800:FontWeight.w600))),
    Text(_money(amount),style:TextStyle(fontWeight:FontWeight.w900,
      color:bold?AppPalette.of(context).accent:AppPalette.of(context).ink)),
  ]);
  void _invoice(BuildContext context,Map<String,dynamic> b,[int? cycle])=>Navigator.push(context,MaterialPageRoute(builder:(_)=>InvoiceScreen(bill:b,initialCycle:cycle)));
  Widget _summary(String label,Object? amount)=>Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(label,style:const TextStyle(color:Colors.white70)),FittedBox(child:Text(_money(amount is num ? amount : 0),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:24)))]));
  Widget _tabs(List<String> labels,int selected,ValueChanged<int> change)=>Container(padding:const EdgeInsets.all(4),decoration:BoxDecoration(color:AppPalette.of(context).subtle,borderRadius:BorderRadius.circular(14)),child:Row(children:List.generate(labels.length,(i)=>Expanded(child:TextButton(style:TextButton.styleFrom(backgroundColor:i==selected?navy:Colors.transparent,foregroundColor:i==selected?Colors.white:AppPalette.of(context).ink,padding:const EdgeInsets.symmetric(vertical:12,horizontal:3)),onPressed:()=>change(i),child:Text(labels[i],textAlign:TextAlign.center,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)))))));
  Widget _panel(String title,IconData icon,List<Widget> children)=>Card(margin:EdgeInsets.zero,child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Row(children:[Icon(icon,color:AppPalette.of(context).accent),const SizedBox(width:8),Expanded(child:Text(title,style:TextStyle(fontWeight:FontWeight.w900,fontSize:18,color:AppPalette.of(context).ink)))]),const SizedBox(height:14),...children])));
  Widget _holdings(Map<String,dynamic> b){
    final p=AppPalette.of(context);
    final initial=billQuantities(b);
    int pieces(Map? sizes)=>(sizes??{}).values.fold<int>(0,(n,v)=>n+(int.tryParse('$v')??0));
    final rows=<({String name,int first,int issued,int returned,int out,String detail})>[];
    for(final spec in [...materialCatalog,...woodCatalog]){
      final wood=woodCatalog.contains(spec);
      int count(String field)=>historyRows(b[field]).fold<int>(0,(n,h)=>n+(wood?
        pieces(h['wood']?[spec.key]):int.tryParse("${h['items']?[spec.key]}")??0));
      final current=wood?Map<String,int>.from(b['balance_wood'][spec.key]):<String,int>{};
      final issued=(wood?pieces(parseWoodSizes(b[spec.key])):initial[spec.key]!)+count('additional_history');
      rows.add((name:spec.label,first:issued-count('additional_history'),issued:issued,returned:count('return_history'),
        out:physical(b,spec),
        detail:current.isEmpty?'':'Rental sizes: ${woodToText(current)}'));
    }
    final active=rows.where((r)=>r.issued!=0||r.returned!=0).toList();
    final unused=rows.where((r)=>r.issued==0&&r.returned==0);
    Widget row(String label,String issued,String returned,String out,{String detail=''})=>Container(
      decoration:BoxDecoration(border:Border(bottom:BorderSide(color:p.border))),
      padding:const EdgeInsets.symmetric(vertical:13),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          Expanded(flex:36,child:Text(label,style:const TextStyle(fontWeight:FontWeight.w700))),
          for(final item in [(20,issued),(27,returned),(17,out)])
            Expanded(flex:item.$1,child:FittedBox(alignment:Alignment.centerRight,fit:BoxFit.scaleDown,
              child:Text(item.$2,style:TextStyle(fontWeight:item.$1==17?FontWeight.w900:FontWeight.w500)))),
        ]),
        if(detail.isNotEmpty)Text(detail,style:Theme.of(context).textTheme.bodySmall)
      ]));
    Widget counts(int first,int extra,int back,int left)=>Wrap(spacing:12,runSpacing:6,children:[
      for(final item in [('First',first,p.accent),('Added',extra,Colors.deepPurpleAccent),('Returned',back,p.positive),('Out',left,p.warning)])
        Text('${item.$1} ${item.$2}',style:TextStyle(color:item.$3,fontWeight:FontWeight.bold)),
    ]);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      MidnightBalance(label:'With customer',amount:'${rows.fold<int>(0,(sum,r)=>sum+r.out)} pcs',
        footer:Text('${rows.where((r)=>r.out>0).length} material types',style:const TextStyle(color:Colors.white))),
      const SizedBox(height:10),
      row('Material','Issued','Returned','Out'),
      for(final r in active)Builder(builder:(ctx){
 final s=[...materialCatalog,...woodCatalog].firstWhere((s)=>s.label==r.name);
 final events=movements(b,s);
 int balance=0;
 final initial=events.where((m)=>m.kind=='Initial').fold<int>(0,(v,m)=>v+m.qty);
 final billed=woodCatalog.contains(s)?pieces(b['balance_wood'][s.key]):b['balance_qty'][s.key];
 final sizes=<String,int>{};
 final lines=<Widget>[];
 for(final m in events){
 balance+=m.qty;
 sizes[m.size]=(sizes[m.size]??0)+m.qty;
 final color=m.kind=='Initial'?Colors.purple:m.kind=='Return'?Colors.orange:Colors.blue;
 lines.add(ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.circle,size:13,color:color),title:Text("${m.kind} ${m.qty>0?'+':''}${m.qty}${m.size.isEmpty?'':' × ${m.size} ft'}"),subtitle:Text(displayDate(m.date)),trailing:Text('$balance pcs')));
 }
 return ExpansionTile(key:PageStorageKey('$billNo-material-${s.key}'),tilePadding:EdgeInsets.zero,childrenPadding:const EdgeInsets.only(bottom:12),title:row(r.name,'${r.issued}','${r.returned}','${r.out}'),subtitle:counts(r.first,r.issued-r.first,r.returned,r.out),children:[
 const Text('Date & movement                 Running balance'),...lines,
 _pair('Initial', '$initial'),_pair('Additional','${r.issued-initial}'),_pair('Total delivered','${r.issued}'),_pair('Returned','${r.returned}'),
 for(final size in sizes.entries)if(size.key.isNotEmpty)_pair('${size.key} ft × ${size.value} pcs','${(double.tryParse(size.key)??0)*size.value} ft'),
 ListTile(leading:const Icon(Icons.inventory_2,color:Colors.green),title:const Text('With customer'),trailing:Text('$balance pcs')),
 if(billed!=balance)_pair('Current rental quantity','$billed pcs'),
 ]);
 }),
      if(active.isEmpty)const Text('No materials issued'),
      if(active.isNotEmpty)GlassCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Total · ${active.fold<int>(0,(v,r)=>v+r.issued)} issued',style:Theme.of(context).textTheme.titleMedium),
        counts(active.fold<int>(0,(v,r)=>v+r.first),active.fold<int>(0,(v,r)=>v+r.issued-r.first),
          active.fold<int>(0,(v,r)=>v+r.returned),active.fold<int>(0,(v,r)=>v+r.out)),
      ])),
      if(unused.isNotEmpty)ExpansionTile(key:PageStorageKey('$billNo-unused'),tilePadding:EdgeInsets.zero,title:Text('Show ${unused.length} unused materials'),
        children:[for(final r in unused)row(r.name,'0','0','0')]),
      ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.share_outlined),
        title:const Text('Share statement'),trailing:const Icon(Icons.chevron_right),
        onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomerMaterialStatementScreen(customerBill:b))))
    ]);
  }
  Widget _cycle(CyclePaymentView view,Map<String,dynamic> bill,List<Map> cycles) {
    final c=view.cycle,p=AppPalette.of(context);
    final statusColor=view.pending<=0?p.positive:view.paid>0?p.warning:p.danger;
    return Container(padding:const EdgeInsets.symmetric(vertical:12),
      decoration:BoxDecoration(border:Border(bottom:BorderSide(color:p.border))),
      child:ExpansionTile(key:PageStorageKey("$billNo-cycle-${c['index']}-${c['start_date']}"),tilePadding:EdgeInsets.zero,initiallyExpanded:view.pending>0,title:Wrap(spacing:8,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[
          Text('Cycle #${view.index}',style:const TextStyle(fontWeight:FontWeight.w900)),
          Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:4),
            decoration:BoxDecoration(color:p.subtle,borderRadius:BorderRadius.circular(20)),
            child:Text(view.status,style:TextStyle(color:statusColor,
              fontWeight:FontWeight.w800,fontSize:12))),
         ]),children:[
        const SizedBox(height:5),
        Text('${displayDate(c['start_date'])} – ${displayDate(c['end_date'])}',
          style:Theme.of(context).textTheme.bodySmall),
        const SizedBox(height:8),
        Wrap(spacing:18,runSpacing:6,children:[
          Text('Charge ${_money(view.charge)}'),Text('Paid ${_money(view.paid)}'),
          Text('Pending ${_money(view.pending)}',style:TextStyle(
            fontWeight:FontWeight.w800,color:statusColor)),
        ]),
        Wrap(spacing:8,children:[
          if(view.pending>0) TextButton.icon(
            onPressed:()=>_recordPayment(context,ref,bill,cycles,selectedCycle:c),
            icon:const Icon(Icons.payments_outlined,size:17),
            label:const Text('Record payment')),
          TextButton.icon(onPressed:()=>_invoice(context,bill,view.index),
            icon:const Icon(Icons.receipt_long_outlined,size:17),
            label:const Text('View / share invoice')),
        ]),
      ]));
  }
  Widget _personCard(BuildContext c,Map<String,dynamic>b){
    final name='${b['name']??'Customer'}'.trim();final closed=b['status']=='closed';
    return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(crossAxisAlignment:CrossAxisAlignment.start,children:[CircleAvatar(radius:24,backgroundColor:const Color(0xffcfe6f7),child:Text(name.isEmpty?'S':name[0].toUpperCase(),style:const TextStyle(color:navy,fontWeight:FontWeight.w900,fontSize:24))),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(name,style:TextStyle(fontWeight:FontWeight.w900,fontSize:22,color:AppPalette.of(context).ink)),Text('${b['mobile']??'—'}',style:const TextStyle(fontWeight:FontWeight.w700)),Text('${b['place']??'—'}')])),const SizedBox(width:6),Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),decoration:BoxDecoration(color:closed?const Color(0xffe4eaf0):const Color(0xffbef2c4),borderRadius:BorderRadius.circular(12)),child:Text(closed?'CLOSED':'OPEN',style:TextStyle(color:closed?navy:const Color(0xff115c24),fontWeight:FontWeight.w900,fontSize:12)))]),const SizedBox(height:10),Text('Started ${displayDate(b['start_date'])} · ${b['cycle_days']??30}-day cycle',style:TextStyle(color:AppPalette.of(context).muted,fontSize:12))])));
  }
  Widget _quantityRow(String label,Object value)=>Padding(padding:const EdgeInsets.symmetric(vertical:7),child:Row(children:[Expanded(child:Text(label)),Text('$value',style:const TextStyle(fontWeight:FontWeight.w700))]));
  Future<void> _shareMovement(Map bill,bool returned,Object? date,List<String> items)async{
    final text=['S.A Traders',returned?'RETURN CHALLAN':'ISSUE CHALLAN',
      "Bill #${bill['bill_no']} · ${displayDate(date)}","${bill['name']} · ${bill['place']??''}",
      ...items,'Material record only · Not final bill'].join('\n');
    await SharePlus.instance.share(ShareParams(text:text));
  }

  Widget _historyCard(BuildContext context,WidgetRef ref,Map<String,dynamic> bill,
      Map entry,{required bool isReturn,required int originalIndex}){
    final items=(entry['items'] as Map?)??const {};
    final wood=(entry['wood'] as Map?)??const {};
    final parts=<String>[];
    for(final spec in materialCatalog){final quantity=(items[spec.key] as num?)?.toInt()??0;if(quantity>0)parts.add('${spec.label}: $quantity');}
    for(final spec in woodCatalog){final raw=wood[spec.key];if(raw is Map&&raw.isNotEmpty){final normalized=raw.map<String,int>((key,value)=>MapEntry('$key',(value as num).toInt()));parts.add('${spec.label}: ${woodToText(normalized)}');}}
    final change=materialEventRentChange(bill,isReturn:isReturn,originalIndex:originalIndex);
    return Card(margin:const EdgeInsets.only(bottom:9),child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(children:[Expanded(child:Text('${isReturn?'Returned':'Added'} · ${displayDate(entry['date'])} · From cycle #${entry['effective_from_cycle']??'—'}${entry['return_group_id']!=null?' · Linked return':''}',style:const TextStyle(fontWeight:FontWeight.w800))),IconButton(tooltip:isReturn?'Edit return':'Edit addition',
      onPressed:bill['settlement']!=null?null:()=>_editHistory(context,ref,entry,originalIndex,isReturn),
      icon:const Icon(Icons.edit_outlined)),
      IconButton(tooltip:isReturn?'Delete return':'Delete addition',
      onPressed:bill['settlement']!=null?null:()=>_deleteHistory(context,ref,entry,originalIndex,isReturn),
      icon:Icon(Icons.delete_outline,color:AppPalette.of(context).danger))]),Text(parts.isEmpty?'No material quantities':parts.join('  •  ')),
      TextButton.icon(onPressed:()=>_shareMovement(bill,isReturn,entry['date'],parts),
        icon:const Icon(Icons.share_outlined),label:Text(isReturn?'Share return slip':'Share issue slip')),
      if(change!=null && change!=0) Padding(padding:const EdgeInsets.only(top:6),
        child:Text('Cycle rent change from #${entry['effective_from_cycle']}: ${change>0?'+':'−'}${_money(change.abs())} per cycle',
          style:TextStyle(color:change<0?AppPalette.of(context).positive:
            AppPalette.of(context).warning,fontWeight:FontWeight.w700))),
      if('${entry['note']??''}'.isNotEmpty)Padding(padding:const EdgeInsets.only(top:6),child:Text('Note: ${entry['note']}')),Text('Recorded by ${entry['created_by']??'—'}',style:Theme.of(context).textTheme.bodySmall?.copyWith(color:AppPalette.of(context).muted))])));
  }
  Future<void> _recordPayment(BuildContext context, WidgetRef ref, Map bill, List<Map> cycles,
      {Map? selectedCycle}) async {
    final entry = await showPaymentEntry(context, bill, cycles,
      selectedCycle:selectedCycle);
    if (entry == null) return;
    try {
      final repository = ref.read(billingRepositoryProvider);
      final raw = await repository.get('bills', '${bill['bill_no']}');
      if (raw == null) throw StateError('Bill no longer exists. Refresh and try again.');
      final now = DateTime.now().toUtc();
      final refreshed = hydrateRentalBill(raw, today: shopDay(now));
      final freshCycles = (refreshed['cycles'] as List).cast<Map>();
      final freshCycle = freshCycles.where((c) =>
        c['index'] == entry.cycle['index'] &&
        c['start_date'] == entry.cycle['start_date'] &&
        c['end_date'] == entry.cycle['end_date']).firstOrNull;
      if (freshCycle == null) throw StateError('The rental cycle changed. Reopen the payment sheet.');
      if (entry.amount > (refreshed['pending'] as num).toDouble() + .001) {
        throw StateError('The payment exceeds the current pending balance.');
      }
      final freshView=billCycleOverview(refreshed).cycles.where((view)=>
        view.index==freshCycle['index']).firstOrNull;
      if(entry.amount>(freshView?.pending??0)+.001) {
        throw StateError('The payment exceeds the selected cycle balance. Refresh and try again.');
      }
      final payments = (raw['payments'] as List? ?? const [])
        .map((p) => Map<String, dynamic>.from(p as Map)).toList();
      final duplicate = payments.any((p) =>
        (p['amount'] as num?)?.toDouble() == moneyRound(entry.amount) &&
        (p['payment_date'] ?? p['date']) == entry.date);
      if (duplicate) {
        if (!context.mounted) return;
        final confirmed = await _confirm(context,
          'A payment of ${moneyLabel(entry.amount)} already exists for ${entry.date}. Save another?');
        if (!confirmed) return;
      }
      payments.add({
        'payment_id': 'pay-${DateTime.now().microsecondsSinceEpoch}',
        'amount': moneyRound(entry.amount),
        'payment_date': entry.date,
        'note': entry.note,
        'method': entry.method,
        'cycle_index': freshCycle['index'],
        'cycle_start_date': freshCycle['start_date'],
        'cycle_end_date': freshCycle['end_date'],
        'created_by': ref.read(authRepositoryProvider).currentUser?.email ?? 'unknown',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      await repository.checkedWrite('bills', raw, {...raw, 'payments': payments});
      ref.invalidate(billDetailProvider(billNo));
      if (context.mounted) _toast(context, 'Payment recorded');
    } catch (error) {
      if (context.mounted) _toast(context, 'Payment not saved: $error');
    }
  }

  Future<void> _materialChange(BuildContext context, WidgetRef ref, Map bill,
      {required bool isReturn}) async {
    final start = parseBillingDate(bill['start_date']);
    if (start == null) { _toast(context, 'Bill start date is missing'); return; }
    if (isReturn) {
      await _saveReturn(context, ref, bill);
      return;
    }
    final entry = await showMaterialEntry(context, bill, isReturn: isReturn);
    if (entry == null) return;
    try {
      final repository = ref.read(billingRepositoryProvider);
      final raw = await repository.get('bills', '${bill['bill_no']}');
      if (raw == null) throw StateError('Bill no longer exists. Refresh and try again.');
      final now = DateTime.now().toUtc();
      final latest = hydrateRentalBill(raw, today: shopDay(now));
      if (isReturn) {
        final balances = latest['balance_qty'] as Map;
        for (final spec in materialCatalog) {
          if (entry.items[spec.key]! > (balances[spec.key] as num).toInt()) {
            throw StateError('Return exceeds outstanding ${spec.label}.');
          }
        }
        final currentWood = latest['balance_wood'] as Map;
        for (final spec in woodCatalog) {
          final available = currentWood[spec.key] as Map? ?? const {};
          for (final size in entry.wood[spec.key]!.entries) {
            if (size.value > ((available[size.key] as num?)?.toInt() ?? 0)) {
              throw StateError('Return exceeds outstanding ${spec.label} ${size.key} ft.');
            }
          }
        }
      }
      final days = (raw['cycle_days'] as num?)?.toInt() ?? 30;
      final effective = cycleIndex(start, days, parseBillingDate(entry.date)!) + 1;
      final field = isReturn ? 'return_history' : 'additional_history';
      final entries = (raw[field] as List? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map)).toList();
      entries.add({
        isReturn ? 'rid' : 'aid': '${isReturn ? 'ret' : 'add'}-${DateTime.now().microsecondsSinceEpoch}',
        'date': entry.date,
        'note': entry.note,
        'effective_from_cycle': effective,
        'items': entry.items,
        'wood': entry.wood,
        'created_by': ref.read(authRepositoryProvider).currentUser?.email ?? 'unknown',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      await repository.checkedWrite('bills', raw, {...raw, field: entries});
      ref.invalidate(billDetailProvider(billNo));
      if (context.mounted) _toast(context, 'Saved; applies from cycle #$effective');
    } catch (error) {
      if (context.mounted) _toast(context, 'Material change not saved: $error');
    }
  }

  Future<List<ReturnAllocation>?> _confirmReturn(BuildContext context,
      List<ReturnAllocation> initial, Map<String, Map<String, dynamic>> bills,
      ReturnDraft draft) async {
    final chosen = Map<String, int>.from(draft.effectiveCycles);
    var split = initial;
    String? error;
    final date = shopDay();
    return showDialog<List<ReturnAllocation>>(context: context, builder: (dialog) =>
      StatefulBuilder(builder: (dialog, refresh) {
        final preview = <Widget>[];
        for (final original in bills.values) {
          final id = '${original['bill_no']}';
          final allocation = split.where((a) => a.billNo == id).firstOrNull;
          final rows = withoutReturnGroup(original, groupId: draft.oldGroupId,
            id: id == draft.billNo ? draft.oldId : null);
          if (allocation == null && rows.length == historyRows(original['return_history']).length) continue;
          final before = hydrateRentalBill(original, today: date);
          final after = hydrateRentalBill({...original, 'return_history': [...rows,
            if (allocation != null) {
              'effective_from_cycle': allocation.effectiveCycle,
              'items': allocation.items, 'wood': allocation.wood,
            }]}, today: date);
          final parts = <String>[
            if (allocation != null) ...[
              for (final s in materialCatalog) if ((allocation.items[s.key] ?? 0) > 0)
                '${s.label} ${allocation.items[s.key]}',
              for (final s in woodCatalog) if (allocation.wood[s.key]!.isNotEmpty)
                '${s.label} ${woodToText(allocation.wood[s.key])}',
            ],
          ];
          final start = parseBillingDate(original['start_date']);
          final days = (original['cycle_days'] as num?)?.toInt() ?? 30;
          final maxCycle = start == null ? 1 : cycleIndex(start, days, parseBillingDate(draft.date)!) + 1;
          preview.add(Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Bill #$id', style: const TextStyle(fontWeight: FontWeight.w800)),
              if (allocation != null) DropdownButtonFormField<int>(
                value: allocation.effectiveCycle, isExpanded: true,
                decoration: const InputDecoration(labelText: 'Charge stops from cycle'),
                items: [for (var i = 1; i <= maxCycle; i++) DropdownMenuItem(
                  value: i, child: Text('Cycle #$i · ${displayDate(start!.add(Duration(days: (i - 1) * days)))}'))],
                onChanged: (value) {
                  if (value == null) return;
                  final proposed = {...chosen, id: value};
                  try {
                    final candidate = ReturnDraft(billNo: draft.billNo, date: draft.date,
                      note: draft.note, items: draft.items, wood: draft.wood,
                      applyToCurrentCycle: draft.applyToCurrentCycle,
                      effectiveCycles: proposed, oldId: draft.oldId,
                      oldGroupId: draft.oldGroupId);
                    final updated = ReturnService(ref.read(billingRepositoryProvider))
                      .preview(candidate, bills.values.toList());
                    refresh(() { chosen..clear()..addAll(proposed); split = updated; error = null; });
                  } catch (e) {
                    refresh(() => error = '$e');
                  }
                }),
              const SizedBox(height:10),
              Text(parts.isEmpty ? 'Return removed from this bill' : parts.join(' · ')),
              Text('Still out after return',style:Theme.of(dialog).textTheme.labelLarge),
              if(!hasOutstandingStock(after))const Text('All items returned'),
              for(final spec in materialCatalog)if(after['balance_qty'][spec.key]>0)
                Text("${spec.label} · ${after['balance_qty'][spec.key]}"),
              for(final spec in woodCatalog)if((after['balance_wood'][spec.key] as Map).isNotEmpty)
                Text("${spec.label} · ${woodToText(after['balance_wood'][spec.key])}"),
              if(after['total_paid']>after['total_due'])Text("Review excess payment of ${_money(after['total_paid']-after['total_due'])}",style:TextStyle(color:AppPalette.of(dialog).danger)),
              Text('Due ${_money(before['pending'] as num)} → ${_money(after['pending'] as num)}',
                style: TextStyle(color: AppPalette.of(context).accent)),
            ])));
        }
        return AlertDialog(title: const Text('Review material return'),
          content: SizedBox(width: 430, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text('Return date ${draft.date}. Choose the cycle for each bill:'),
              const SizedBox(height: 10), ...preview,
              if (error != null) Text(error!, style: TextStyle(color: AppPalette.of(dialog).danger))]))),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog),
            child: const Text('Back')), FilledButton(onPressed: error == null ? () =>
              Navigator.pop(dialog, split) : null,
            child: const Text('Confirm return'))]);
      }));
  }

  Future<void> _saveReturn(BuildContext context, WidgetRef ref, Map bill,
      {Map? selected}) async {
    try {
      final service = ReturnService(ref.read(billingRepositoryProvider));
      final groupId = selected?['return_group_id'] as String?;
      final related = await service.customerBills(billNo);
      final linked = selected == null ? <Map<String, dynamic>>[] :
        await service.groupBills(billNo, groupId);
      final byId = <String, Map<String, dynamic>>{
        for (final b in [...related, ...linked]) '${b['bill_no']}': b,
      };
      if (selected != null && groupId == null && selected['rid'] == null) {
        throw StateError('This older return has no ID. Refresh and use the bill’s existing edit option.');
      }
      final oldRows = <Map<String, dynamic>>[];
      if (selected != null) {
        for (final b in byId.values) {
          oldRows.addAll(historyRows(b['return_history']).where((row) =>
            belongsToReturnGroup(row, groupId: groupId,
              id: '${b['bill_no']}' == billNo ? '${selected['rid']}' : null)));
        }
      }
      final initial = selected == null ? null : <String, dynamic>{
        ...selected,
        'items': {for (final s in materialCatalog) s.key: oldRows.fold<int>(0, (n, r) =>
          n + (((r['items'] as Map?)?[s.key] as num?)?.toInt() ?? 0))},
        'wood': {for (final s in woodCatalog) s.key: <String, int>{
          for (final r in oldRows)
            for (final e in ((r['wood'] as Map?)?[s.key] as Map? ?? const {}).entries)
              '${e.key}': oldRows.fold<int>(0, (n, row) => n +
                (((row['wood'] as Map?)?[s.key] as Map?)?['${e.key}'] as num? ?? 0).toInt()),
        }},
      };
      final now = DateTime.now().toUtc();
      final today = shopDay(now);
      final usable = byId.values.map((b) => hydrateRentalBill({
        ...b, 'return_history': withoutReturnGroup(b, groupId: groupId,
          id: '${b['bill_no']}' == billNo ? (selected == null ? null : selected['rid'] as String?) : null),
      }, today: today)).toList();
      final primary = usable.firstWhere((b) => '${b['bill_no']}' == billNo);
      if (!context.mounted) return;
      final entry = await showMaterialEntry(context, primary, isReturn: true,
        initial: initial, otherBills: usable.where((b) =>
          '${b['bill_no']}' != billNo && b['status'] != 'closed' &&
          sameRentalCustomer(primary, b)).toList());
      if (entry == null) return;
      final draft = ReturnDraft(billNo: billNo, date: entry.date, note: entry.note,
        items: entry.items, wood: entry.wood,
        applyToCurrentCycle: entry.applyToCurrentCycle,
        effectiveCycles: {
          for (final b in byId.values)
            if (selected != null)
              for (final row in historyRows(b['return_history']))
                if (belongsToReturnGroup(row, groupId: groupId,
                  id: '${b['bill_no']}' == billNo ? selected['rid'] as String? : null))
                  if (parseBillingDate(b['start_date']) != null &&
                    (row['effective_from_cycle'] as num).toInt() <= cycleIndex(
                      parseBillingDate(b['start_date'])!,
                      (b['cycle_days'] as num?)?.toInt() ?? 30,
                      parseBillingDate(entry.date)!) + 1)
                    '${b['bill_no']}': (row['effective_from_cycle'] as num).toInt(),
          billNo: entry.effectiveCycle!,
        },
        oldId: selected == null ? null : selected['rid'] as String?, oldGroupId: groupId);
      final split = service.preview(draft, byId.values.toList());
      if (!context.mounted) return;
      final confirmed = await _confirmReturn(context, split, byId, draft);
      if (confirmed == null) return;
      final finalDraft = ReturnDraft(billNo: draft.billNo, date: draft.date,
        note: draft.note, items: draft.items, wood: draft.wood,
        applyToCurrentCycle: draft.applyToCurrentCycle,
        effectiveCycles: {for (final a in confirmed) a.billNo: a.effectiveCycle},
        oldId: draft.oldId, oldGroupId: draft.oldGroupId);
      await service.save(finalDraft, confirmed, byId.values.toList(),
        ref.read(authRepositoryProvider).currentUser?.email ?? 'unknown');
      ref.invalidate(billDetailProvider(billNo));
      if (context.mounted) _toast(context, 'Return saved across ${confirmed.length} bill(s)');
    } catch (error) {
      if (context.mounted) _toast(context, 'Return not saved: $error');
    }
  }
  Future<bool> _verifyDelete(BuildContext context, String title) async {
    final password = TextEditingController();
    try {
      return await showDialog<bool>(context: context, builder: (dialog) {
        bool busy = false;
        String? error;
        return StatefulBuilder(builder: (dialog, update) => AlertDialog(
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('This removes one entry and recalculates the bill. Enter your Firebase account password to confirm.'),
              const SizedBox(height: 12),
              TextField(controller: password, obscureText: true, autofocus: true,
                decoration: const InputDecoration(labelText: 'Account password'),
                onSubmitted: (_) {}),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 10),
                child: Text(error!, style: TextStyle(color: AppPalette.of(dialog).danger))),
            ]),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(dialog, false),
              child: const Text('Cancel')),
            FilledButton(onPressed: busy ? null : () async {
              if (password.text.isEmpty) {
                update(() => error = 'Enter your password.');
                return;
              }
              update(() { busy = true; error = null; });
              try {
                await ref.read(authRepositoryProvider).verifyPassword(password.text);
                if (dialog.mounted) Navigator.pop(dialog, true);
              } catch (_) {
                if (dialog.mounted) update(() {
                  busy = false;
                  error = 'Password verification failed. Check your account password.';
                });
              }
            }, child: const Text('Verify & delete')),
          ]));
      }) ?? false;
    } finally {
      password.dispose();
    }
  }

  Future<void> _deleteHistory(BuildContext context, WidgetRef ref, Map entry,
      int originalIndex, bool isReturn) async {
    if (!await _verifyDelete(context, isReturn ? 'Delete return?' : 'Delete addition?')) return;
    if (isReturn && entry['rid'] != null) {
      try {
        await ReturnService(ref.read(billingRepositoryProvider)).delete(billNo, entry,
          ref.read(authRepositoryProvider).currentUser?.email ?? 'unknown');
        ref.invalidate(billDetailProvider(billNo));
        if (context.mounted) _toast(context, 'Return deleted from all linked bills');
      } catch (error) {
        if (context.mounted) _toast(context, 'Could not delete return: $error');
      }
      return;
    }
    try {
      final repository = ref.read(billingRepositoryProvider);
      final raw = await repository.get('bills', billNo);
      if (raw == null) throw StateError('Bill not found.');
      final field = isReturn ? 'return_history' : 'additional_history';
      final rows = historyRows(raw[field]);
      final index = historyIndex(rows, entry, originalIndex, isReturn ? 'rid' : 'aid');
      final removed = rows.removeAt(index);
      final audit = historyRows(raw['history_audit'])..add({
        'action': 'deleted', 'type': field, 'entry': removed,
        'by': ref.read(authRepositoryProvider).currentUser?.email,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
      final updated = {...raw, field: rows, 'history_audit': audit};
      validateMaterialLedger(updated);
      await repository.checkedWrite('bills', raw, updated);
      ref.invalidate(billDetailProvider(billNo));
      if (context.mounted) _toast(context, 'Entry deleted');
    } catch (error) {
      if (context.mounted) _toast(context, 'Could not delete entry: $error');
    }
  }

  Future<void> _editHistory(BuildContext context, WidgetRef ref, Map selected,
      int originalIndex, bool isReturn) async {
    if (isReturn && selected['rid'] != null) {
      await _saveReturn(context, ref, const {}, selected: selected);
      return;
    }
    try {
      final repository = ref.read(billingRepositoryProvider);
      final raw = await repository.get('bills', billNo);
      if (raw == null) throw StateError('Bill not found.');
      final field = isReturn ? 'return_history' : 'additional_history';
      final rows = historyRows(raw[field]);
      final index = historyIndex(rows, selected, originalIndex, isReturn ? 'rid' : 'aid');
      final previous = rows.removeAt(index);
      final now = DateTime.now().toUtc();
      final without = hydrateRentalBill({...raw, field: rows},
        today: shopDay(now));
      if (!context.mounted) return;
      final entry = await showMaterialEntry(context, without,
        isReturn: isReturn, initial: previous);
      if (entry == null) return;
      final start = parseBillingDate(raw['start_date']);
      if (start == null) throw StateError('Bill start date is missing.');
      final fresh = await repository.get('bills', billNo);
      if (fresh == null) throw StateError('Bill no longer exists.');
      final latest = historyRows(fresh[field]);
      final position = historyIndex(latest, selected, originalIndex,
        isReturn ? 'rid' : 'aid');
      final old = latest[position];
      latest[position] = {...old, 'date': entry.date, 'note': entry.note,
        'items': entry.items, 'wood': entry.wood,
        'effective_from_cycle': isReturn ? entry.effectiveCycle! :
          cycleIndex(start, (fresh['cycle_days'] as num?)?.toInt() ?? 30,
            parseBillingDate(entry.date)!) + 1,
        'edited_by': ref.read(authRepositoryProvider).currentUser?.email,
        'edited_at': DateTime.now().toUtc().toIso8601String()};
      final audit = historyRows(fresh['history_audit'])..add({
        'action': 'edited', 'type': field, 'before': old, 'after': latest[position],
        'by': ref.read(authRepositoryProvider).currentUser?.email,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
      final updated = {...fresh, field: latest, 'history_audit': audit};
      validateMaterialLedger(updated);
      await repository.checkedWrite('bills', fresh, updated);
      ref.invalidate(billDetailProvider(billNo));
      if (context.mounted) _toast(context, 'Material entry updated');
    } catch (error) {
      if (context.mounted) _toast(context, 'Could not edit entry: $error');
    }
  }

  Future<void> _deletePayment(BuildContext context, WidgetRef ref,
      Map selected, int originalIndex) async {
    if (!await _verifyDelete(context, 'Delete payment?')) return;
    try {
      final repository = ref.read(billingRepositoryProvider);
      final raw = await repository.get('bills', billNo);
      if (raw == null) throw StateError('Bill not found.');
      final payments = historyRows(raw['payments']);
      final index = historyIndex(payments, selected, originalIndex, 'payment_id');
      final removed = payments.removeAt(index);
      final audit = historyRows(raw['payment_audit'])..add({
        'action': 'deleted', 'payment': removed,
        'deleted_by': ref.read(authRepositoryProvider).currentUser?.email,
        'deleted_at': DateTime.now().toUtc().toIso8601String(),
      });
      await repository.checkedWrite('bills', raw, {...raw, 'payments': payments, 'payment_audit': audit});
      ref.invalidate(billDetailProvider(billNo));
      if (context.mounted) _toast(context, 'Payment deleted');
    } catch (error) {
      if (context.mounted) _toast(context, 'Could not delete payment: $error');
    }
  }

  Future<void> _editPayment(BuildContext context, WidgetRef ref,
      Map selected, int originalIndex) async {
    try {
      final repository = ref.read(billingRepositoryProvider);
      final raw = await repository.get('bills', billNo);
      if (raw == null) throw StateError('Bill not found.');
      final payments = historyRows(raw['payments']);
      final index = historyIndex(payments, selected, originalIndex, 'payment_id');
      final previous = payments.removeAt(index);
      final now = DateTime.now().toUtc();
      final without = hydrateRentalBill({...raw, 'payments': payments},
        today: shopDay(now));
      if (!context.mounted) return;
      final entry = await showPaymentEntry(context, without,
        (without['cycles'] as List).cast<Map>(), initial: previous);
      if (entry == null) return;
      final fresh = await repository.get('bills', billNo);
      if (fresh == null) throw StateError('Bill no longer exists.');
      final latest = historyRows(fresh['payments']);
      final position = historyIndex(latest, selected, originalIndex, 'payment_id');
      final old = latest.removeAt(position);
      final remaining = hydrateRentalBill({...fresh, 'payments': latest},
        today: shopDay(now));
      if (entry.amount > (remaining['pending'] as num).toDouble() + .001) {
        throw StateError('Amount exceeds the updated pending balance.');
      }
      final cycle = (remaining['cycles'] as List).cast<Map>().where((item) =>
        item['index'] == entry.cycle['index'] &&
        item['start_date'] == entry.cycle['start_date'] &&
        item['end_date'] == entry.cycle['end_date']).firstOrNull;
      if (cycle == null) throw StateError('Rental cycle changed. Reopen and try again.');
      final freshView=billCycleOverview(remaining).cycles.where((view)=>
        view.index==cycle['index']).firstOrNull;
      if(entry.amount>(freshView?.pending??0)+.001) {
        throw StateError('Amount exceeds the selected cycle balance.');
      }
      final edited = {...old, 'amount': moneyRound(entry.amount),
        'payment_date': entry.date, 'method': entry.method, 'note': entry.note,
        'cycle_index': cycle['index'], 'cycle_start_date': cycle['start_date'],
        'cycle_end_date': cycle['end_date'],
        'edited_by': ref.read(authRepositoryProvider).currentUser?.email,
        'edited_at': DateTime.now().toUtc().toIso8601String()};
      latest.insert(position, edited);
      final audit = historyRows(fresh['payment_audit'])..add({
        'action': 'edited', 'before': old, 'after': edited,
        'by': ref.read(authRepositoryProvider).currentUser?.email,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
      await repository.checkedWrite('bills', fresh, {...fresh, 'payments': latest, 'payment_audit': audit});
      ref.invalidate(billDetailProvider(billNo));
      if (context.mounted) _toast(context, 'Payment updated');
    } catch (error) {
      if (context.mounted) _toast(context, 'Could not edit payment: $error');
    }
  }
  Future<bool> _verifyBillAction(BuildContext context,String title,String detail) async {
    final password=TextEditingController();
    try {
      return await showDialog<bool>(context:context,builder:(dialog) {
        var busy=false;String? error;
        return StatefulBuilder(builder:(dialog,update)=>AlertDialog(
          title:Text(title),content:Column(mainAxisSize:MainAxisSize.min,
            crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(detail),const SizedBox(height:14),
              TextField(controller:password,obscureText:true,autofocus:true,
                decoration:const InputDecoration(labelText:'Firebase account password')),
              if(error!=null) Padding(padding:const EdgeInsets.only(top:10),
                child:Text(error!,style:TextStyle(color:AppPalette.of(dialog).danger))),
            ]),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(dialog,false),
              child:const Text('Cancel')),
              FilledButton(onPressed:busy?null:() async {
                if(password.text.isEmpty) {update(()=>error='Enter your password.');return;}
                update(() {busy=true;error=null;});
                try {
                  await ref.read(authRepositoryProvider).verifyPassword(password.text);
                  if(dialog.mounted) Navigator.pop(dialog,true);
                } catch(_) {if(dialog.mounted) update(() {
                  busy=false;error='Password verification failed.';
                });}
              },child:Text(title))]));
      }) ?? false;
    } finally {password.dispose();}
  }
  Future<void> _close(BuildContext context,WidgetRef ref,Map bill) async {
    try {
      final repo=ref.read(billingRepositoryProvider);
      final raw=await repo.get('bills',billNo);
      if(raw==null||raw['status']=='closed') throw StateError('Reopen the bill to check its status.');
      final today=shopDay();
      final current=hydrateRentalBill(raw,today:today);
      if(!context.mounted)return;
      final deposit=current['advance_locked'] as num;
      final due=current['pending'] as num;
      final stock=hasOutstandingStock(current);
      final ready=!stock&&due==0&&current['total_paid']==current['total_due'];
      final confirmed=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
        title:const Text('Final settlement'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          _pair('Rent & fees',_money(current['total_due'])),
          _pair('Paid',_money(current['total_paid'])),
          _pair('Due',_money(due)),
          _pair('Deposit',_money(deposit)),
          const Divider(),
          if(stock)const Text('Return outstanding materials before closing.'),
          if(due>0)const Text('Record the remaining payment first.'),
          if(current['total_paid']>current['total_due'])const Text('Review excess payments before closing.'),
          if(ready)Text(deposit>0?'Confirm only after refunding ${_money(deposit)} to the customer. This records the refund without transferring funds.':'All materials returned and charges paid.'),
        ])),
        actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Back')),
          if(ready)FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(deposit>0?'Refund completed':'Continue'))]));
      if(confirmed!=true||!context.mounted)return;
      if(!await _verifyBillAction(context,'Close bill','Stop rental cycles for #$billNo?'))return;
      final now=DateTime.now().toUtc();
      if(today!=shopDay(now))throw StateError('Date changed. Review settlement again.');
      await repo.checkedWrite('bills',raw,{...raw,'status':'closed','closed_at':dateKey(today),
        'settlement':{'deposit_refunded':deposit,'paid':current['total_paid'],'date':dateKey(today)},
        'closed_by':ref.read(authRepositoryProvider).currentUser?.email,
        'closed_at_iso':now.toIso8601String()});
      ref.invalidate(billDetailProvider(billNo));
      if(context.mounted) _toast(context,'Bill closed');
    } catch(error) {if(context.mounted) _toast(context,'Could not close bill: $error');}
  }
  Future<void> _deleteBill(BuildContext context,WidgetRef ref) async {
    if(!await _verifyBillAction(context,'Delete bill',
      'Permanently delete bill #$billNo? This cannot be undone.')) return;
    try {await ref.read(billingRepositoryProvider).delete('bills',billNo);
      if(context.mounted) Navigator.pop(context);
    } catch(error) {if(context.mounted) _toast(context,'Could not delete bill: $error');}
  }
  Future<bool> _confirm(BuildContext context,String text) async =>
    await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(
      content:Text(text),actions:[
        TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Confirm')),
      ])) ?? false;
  void _toast(BuildContext context,String text)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));
}

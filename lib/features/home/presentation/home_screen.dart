import '../../../core/shop_language.dart';
import '../../receipts.dart';
import '../../billing/presentation/bills_screen.dart';
import '../../inventory/presentation/inventory_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../billing/domain/bill_detail_view.dart';
import '../../billing/domain/movements.dart';
import '../../../core/constants.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../billing/presentation/bill_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass_design.dart';
import '../../../core/widgets/common.dart';
import '../../billing/domain/billing_calculator.dart';
import '../../billing/presentation/bill_detail_screen.dart';
import '../../notifications/data/reminder_service.dart';
import '../../notifications/presentation/notifications_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key,required this.onNavigate,this.onCreate});
  final VoidCallback? onCreate;
  final ValueChanged<int> onNavigate;

  @override Widget build(BuildContext context,WidgetRef ref) {
    ref.listen(billsProvider,(previous,next) {
      if(next.hasValue) ReminderService.refreshFromCloud();
    });
    final bills=ref.watch(hydratedBillsProvider);
    final active=bills.where((b)=>b['status']!='closed').toList();
    final paid=active.fold<double>(0,(v,b)=>v+(b['total_paid'] as num).toDouble());
    final pending=active.fold<double>(0,(v,b)=>v+(b['pending'] as num).toDouble());
    final today=shopDay();

    final unpaid=active.where((b)=>b['pending']>0).toList()
      ..sort((a,b)=>(b['pending'] as num).compareTo(a['pending'] as num));
    final book=active.map((b)=>CollectionEntry(b,today)).toList();
    final outside=book.fold<int>(0,(v,r)=>v+r.outside);
    final reminders=[for(final r in book)if(r.amount>0 && r.dueDate.isNotEmpty)
      {'billNo':r.id,'name':r.bill['name']??'Customer','date':r.dueDate,'balance':r.amount}];
    final todayItems=reminders.where((r)=>r['date']==dateKey(today)).toList();

    final lateRows=reminders.where((r)=>"${r['date']}".compareTo(dateKey(today))<0).toList()..sort((a,b)=>"${a['date']}".compareTo("${b['date']}"));
    final months=<String,double>{for(int i=5;i>=0;i--)dateKey(DateTime.utc(today.year,today.month-i)).substring(0,7):0};
    final activity=<String>[];
    for(final b in bills){
      void add(String what)=>activity.add("#${b['bill_no']} · ${b['name']} · $what");
      if(b['start_date']==dateKey(today))add('Initial delivery');
      for(final key in ['payments','additional_history','return_history']){
        for(final r in (b[key] as List? ?? const []).whereType<Map>()){
          final date="${r['payment_date']??r['date']}";
          if(key=='payments'&&date.length>=7&&months.containsKey(date.substring(0,7)))months[date.substring(0,7)]=months[date.substring(0,7)]!+((r['amount'] as num?)??0).toDouble();
          if(date==dateKey(today))add(key=='payments'?'Received ${moneyLabel(r['amount'])}':key=='return_history'?'Return':'Additional delivery');
        }
      }
    }
    final peak=months.values.fold<double>(1,(a,b)=>a>b?a:b);
    final dueToday=todayItems.fold<double>(0,(v,row)=>v+((row['balance'] as num?)?.toDouble()??0));
    final dueNumbers=todayItems.map((item)=>'${item['billNo']}').toSet();
    final collected=bills.expand((b)=>(b['payments'] as List? ?? const []).cast<Map>())
      .where((row)=>(row['payment_date']??row['date'])==dateKey(today))
      .fold<double>(0,(sum,row)=>sum+((row['amount'] as num?)??0));
    active.sort((a,b)=>'${b['created_at']??b['start_date']}'.compareTo('${a['created_at']??a['start_date']}'));
    Future<void> movement(bool back) async {
      final id=await showModalBottomSheet<String>(context:context,showDragHandle:true,
        builder:(sheet)=>SafeArea(child:ListView(shrinkWrap:true,children:[
          Padding(padding:const EdgeInsets.all(16),child:ShopText(back?'Return to which bill?':'Issue on which bill?',style:Theme.of(sheet).textTheme.titleLarge)),
          if(active.isEmpty)const ListTile(title:ShopText('No open rental bills')),
          for(final b in active)ListTile(leading:const Icon(Icons.receipt_long_outlined),
            title:ShopText("${b['name']} · #${b['bill_no']}"),subtitle:ShopText("${b['place']??''}"),
            onTap:()=>Navigator.pop(sheet,"${b['bill_no']}")),
        ])));
      if(id!=null&&context.mounted)await Navigator.push(context,MaterialPageRoute(
        builder:(_)=>BillDetailScreen(billNo:id,initialTab:2,initialReturn:back)));
    }
    final p=AppPalette.of(context);
    void showCentre(String filter)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CollectionCentre(filter:filter)));
    void collections()=>showCentre('Pending');

    void openAlerts()=>Navigator.push(context,
      MaterialPageRoute(builder:(_)=>const NotificationsScreen()));
    return GlassBackdrop(child:Scaffold(backgroundColor:Colors.transparent,
      appBar:AppBar(backgroundColor:Colors.transparent,
        title:Row(children:[
          Container(width:38,height:38,alignment:Alignment.center,
            decoration:BoxDecoration(color:p.subtle,border:Border.all(color:p.accent),borderRadius:BorderRadius.circular(12)),
            child:ShopText('SA',style:TextStyle(color:p.accent,fontWeight:FontWeight.w700,fontSize:18))),
          const SizedBox(width:10),
          const Flexible(child:ShopText('S.A Traders',maxLines:1,overflow:TextOverflow.ellipsis)),
        ]),
        actions:[IconButton(tooltip:'Reports',icon:const Icon(Icons.insights_outlined),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ReportsScreen()))),
          IconButton(tooltip:'Notifications',onPressed:openAlerts,
          icon:const Icon(Icons.notifications_active_outlined))]),
      body:AppPageWidth(child:RefreshIndicator(onRefresh:() async {
        await ref.refresh(billsProvider.future);
      },child:ListView(key:const PageStorageKey('dashboard-scroll'),
        padding:const EdgeInsets.fromLTRB(16,8,16,110),children:[
          Row(children:[Expanded(child:ShopText('Rental overview',style:Theme.of(context).textTheme.titleMedium)),
            IconButton(tooltip:'Search all bills and customers',onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BillsScreen(global:true))),icon:const Icon(Icons.search)),
            IconButton(tooltip:'Inventory',onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const InventoryScreen())),icon:const Icon(Icons.inventory_2_outlined)),
          ]),
          const SizedBox(height:12),
          InkWell(onTap:collections,child:MidnightBalance(label:'Outstanding',amount:moneyLabel(pending),
            footer:Wrap(spacing:12,runSpacing:4,children:[
              const ShopText('Collected today',style:TextStyle(color:Colors.white)),
              ShopText(moneyLabel(collected),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold)),
              ShopText('${unpaid.length} pending bills  ›',style:const TextStyle(color:Colors.white)),
            ]))),
          const SizedBox(height:20),
          Row(children:[
            _action(context,'New bill',Icons.note_add_outlined,onCreate??()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BillFormScreen()))),
            _action(context,'Receive',Icons.south_west_rounded,collections),
            _action(context,'Issue',Icons.send_outlined,()=>movement(false)),
            _action(context,'Return',Icons.undo_rounded,()=>movement(true)),
          ]),
          const SizedBox(height:18),
          GlassCard(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            TextButton.icon(onPressed:collections,icon:const Icon(Icons.account_balance_wallet_outlined),label:const ShopText('Collection Centre  ›')),
            Wrap(spacing:6,children:[
              for(final item in [
                ('Due today','${todayItems.length} due today · ${moneyLabel(dueToday)}',p.warning),
                ('Overdue','${lateRows.length} overdue',p.danger),
                ('Renewals','${book.where((r)=>r.renewal.isNotEmpty).length} renewals in 7 days',p.accent),
                ('All bills','${active.length} active bills',p.ink),
                ('Materials','$outside pcs outside',p.positive),
              ])ActionChip(label:ShopText(item.$2,style:TextStyle(color:item.$3)),onPressed:()=>showCentre(item.$1)),
            ]),
            ShopText('Received ${moneyLabel(paid)}'),
            const MoneyToGive(),
          ])),

          const SizedBox(height:12),
          const SectionTitle('Attention required'),
          if(lateRows.isEmpty&&todayItems.isEmpty)const ShopText('No overdue or due-today rentals'),
          for(final r in [...lateRows,...todayItems].take(4))ListTile(contentPadding:EdgeInsets.zero,title:ShopText("${r['name']} · #${r['billNo']}"),subtitle:ShopText("Due ${r['date']}"),trailing:ShopText(moneyLabel(r['balance'])),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>BillDetailScreen(billNo:"${r['billNo']}")))),
          ExpansionTile(key:const PageStorageKey('dashboard-stock'),title:const ShopText('Available stock'),children:[Consumer(builder:(_,ref,__)=>ref.watch(inventoryProvider).when(loading:()=>const LinearProgressIndicator(),error:(_,__)=>const ShopText('Stock unavailable'),data:(rows){
            final stock={for(final r in rows)r['item']:r['stock_qty']};
            return Column(children:[for(final s in materialCatalog)Builder(builder:(_){
              final out=active.fold<int>(0,(v,b)=>v+physical(b,s));
              final total=stock[s.key];
              return ListTile(title:ShopText(s.label),subtitle:ShopText('$out outside'),trailing:ShopText(total is num?'${total-out} available':'Stock unset'));
            })]);
          }))]),
          ExpansionTile(key:const PageStorageKey('dashboard-activity'),title:ShopText("Today's activity (${activity.length})"),children:[if(activity.isEmpty)const ListTile(title:ShopText('No activity today')),for(final item in activity)ListTile(title:ShopText(item))]),
          ExpansionTile(key:const PageStorageKey('dashboard-month'),title:ShopText('This month · ${moneyLabel(months.values.last)}'),children:[for(final m in months.entries)ListTile(title:ShopText('${m.key}   ${moneyLabel(m.value)}'),subtitle:LinearProgressIndicator(value:(m.value/peak).clamp(0.0,1.0).toDouble()))]),
          Row(children:[Expanded(child:ShopText('Recent Bills',
            style:Theme.of(context).textTheme.titleLarge)),
            TextButton(onPressed:()=>onNavigate(1),child:const ShopText('View all'))]),
          const SizedBox(height:8),
          if(active.isEmpty)
            const GlassCard(child:EmptyState(title:'No active bills yet',
              description:'Create a rental bill to start tracking payments and cycles.'))
          else ...active.take(6).map((bill)=>Padding(
            padding:const EdgeInsets.only(bottom:9),
            child:_BillTile(bill:bill,dueToday:dueNumbers.contains('${bill['bill_no']}'),
              onTap:()=>Navigator.push(context,MaterialPageRoute(
                builder:(_)=>BillDetailScreen(billNo:'${bill['bill_no']}')))))),
        ])))),
    );
  }
}

Widget _action(BuildContext context,String label,IconData icon,VoidCallback tap){
  final p=AppPalette.of(context);
  return Expanded(child:InkWell(onTap:tap,borderRadius:BorderRadius.circular(16),
    child:Column(children:[
      Container(width:56,height:56,decoration:BoxDecoration(shape:BoxShape.circle,
        border:Border.all(color:p.border),gradient:LinearGradient(begin:Alignment.topLeft,
        end:Alignment.bottomRight,colors:[p.subtle,p.surface])),
        child:Icon(icon,color:p.accent,size:25)),
      const SizedBox(height:7),
      FittedBox(fit:BoxFit.scaleDown,child:ShopText(label,style:TextStyle(color:p.ink,fontSize:13,fontWeight:FontWeight.w700))),
    ])));
}

class _BillTile extends StatelessWidget {
  const _BillTile({required this.bill,required this.dueToday,required this.onTap});
  final Map<String,dynamic> bill;
  final bool dueToday;
  final VoidCallback onTap;
  @override Widget build(BuildContext context) {
    final name='${bill['name']??'Customer'}'.trim();
    final display=name.isEmpty?'Customer':name;
    final pending=(bill['pending'] as num? ?? 0).toDouble();
    final state=pending<=0?GlassStatus.received:
      dueToday?GlassStatus.dueToday:GlassStatus.pending;
    final p=AppPalette.of(context);
    return Semantics(button:true,label:'Open bill ${bill['bill_no']} for $display',
      child:GlassCard(onTap:onTap,padding:const EdgeInsets.symmetric(horizontal:15,vertical:13),
        child:Row(children:[
          Container(width:38,height:38,decoration:BoxDecoration(color:p.subtle,
            borderRadius:BorderRadius.circular(12)),
            child:Icon(Icons.receipt_long_outlined,color:p.accent,size:20)),
          const SizedBox(width:10),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            ShopText(display,maxLines:1,overflow:TextOverflow.ellipsis,
              style:Theme.of(context).textTheme.titleMedium),
            ShopText('Bill #${bill['bill_no']}',maxLines:1,overflow:TextOverflow.ellipsis,
              style:Theme.of(context).textTheme.bodySmall),
          ])),
          const SizedBox(width:6),
          Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
            ShopText(moneyLabel(pending),maxLines:1,
              style:TextStyle(fontWeight:FontWeight.w700,color:p.ink)),
            const SizedBox(height:4),
            GlassStatusChip(status:state),
          ]),
          const SizedBox(width:5),Icon(Icons.chevron_right,color:p.muted,size:18),
        ])));
  }
}

// Display-only projections. Keep ledger balances authoritative.
int piecesOutside(Map<String,dynamic> b) =>
    [...materialCatalog,...woodCatalog].fold<int>(0,(n,s)=>n+physical(b,s));

class CollectionEntry {
  CollectionEntry(this.bill, DateTime today) {
    final cycles = billCycleOverview(bill);
    final start = cycles.pendingCycles.firstOrNull?.cycle['start_date'] ?? bill['start_date'];
    final day = DateTime.utc(today.year,today.month,today.day);
    final due = parseBillingDate(start);
    if (due != null && amount > 0) {
      age = day.difference(DateTime.utc(due.year,due.month,due.day)).inDays;
      dueDate = dateKey(due);
    }
    final end = parseBillingDate(cycles.cycles.lastOrNull?.cycle['end_date']);
    if(end != null && bill['settlement']==null){
      final next = DateTime.utc(end.year,end.month,end.day+1);
      if(next.isAfter(day) && next.difference(day).inDays<=7 && outside>0){
        renewal=dateKey(next);
      }
    }
  }
  final Map<String,dynamic> bill;
  late final int outside=piecesOutside(bill);
  int? age;
  String dueDate='', renewal='';
  double get amount => (bill['pending'] as num).toDouble();
  String get id => "${bill['bill_no']}";
  String get phone => "${bill['mobile']??''}".replaceAll(RegExp(r'\D'),'');
  String get status => amount<=0?'Paid':age==null?'Pending':age==0?'Due today':
      age!<0?'Upcoming':age!>7?'8+ days':'1–7 days';
  bool matches(String filter) => switch(filter){
    'All bills'=>true,
    'Pending'=>amount>0,
    'Overdue'=>(age??0)>0,
    'Renewals'=>renewal.isNotEmpty,
    'Materials'=>outside>0,
    _=>filter==status,
  };
}

class CollectionCentre extends ConsumerStatefulWidget {
  const CollectionCentre({super.key,this.filter='Pending'});
  final String filter;
  @override ConsumerState<CollectionCentre> createState()=>_CentreState();
}

class _CentreState extends ConsumerState<CollectionCentre> {
  late String filter=widget.filter;
  String query='';
  Future<void> contact(CollectionEntry r,bool message) async {
    final phone=r.phone.length==10?'91${r.phone}':r.phone;
    final note="Hello ${r.bill['name']}, S.A Traders rental bill #${r.id} (${r.bill['place']??''}) has a pending balance of ${moneyLabel(r.amount)}. Please share payment details if already paid. Thank you.";
    final tamil="வணக்கம் ${billPerson(r.bill,Output.reminder)}, S.A Traders வாடகை பில் #${r.id} (${billPerson(r.bill,Output.reminder,site:true)}) நிலுவை ${moneyLabel(r.amount)}. ஏற்கெனவே செலுத்தியிருந்தால் விவரங்களைப் பகிரவும். நன்றி.";
    final uri=message?Uri.https('wa.me','/$phone',{'text':bilingual(note,tamil,languages.mode(Output.reminder),separator:'\n\n')}):Uri(scheme:'tel',path:'+$phone');
    try {
      if(await launchUrl(uri,mode:LaunchMode.externalApplication))return;
    } catch (_) {}
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:ShopText('Could not open contact app')));
  }

  @override Widget build(BuildContext context){
    final today=shopDay();
    final entries=ref.watch(hydratedBillsProvider).where((b)=>b['status']!='closed')
        .map((b)=>CollectionEntry(b,today)).where((r)=>r.matches(filter) &&
        "${r.bill['name']} ${r.bill['place']} #${r.id} ${r.phone}".toLowerCase().contains(query)).toList()
        ..sort((a,b)=>filter=='Renewals'?a.renewal.compareTo(b.renewal):
            (b.age??-9999).compareTo(a.age??-9999));
    final total=entries.fold<double>(0,(v,e)=>v+e.amount);
    final p=AppPalette.of(context);
    return Scaffold(appBar:AppBar(title:const ShopText('Collection Centre')),body:SafeArea(
      child:ListView.builder(padding:const EdgeInsets.all(14),itemCount:entries.length+2,
        itemBuilder:(context,index){
          if(index==0)return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Customer, site, phone or bill'),
              onChanged:(v)=>setState(()=>query=v.trim().toLowerCase())),
            const SizedBox(height:10),
            Wrap(spacing:6,children:[for(final label in ['Pending','Due today','Overdue','1–7 days','8+ days','Renewals','Paid','Materials','All bills'])
              ChoiceChip(label:ShopText(label),selected:filter==label,onSelected:(_)=>setState(()=>filter=label))]),
            const Divider(),
            ShopText('${entries.length} open bills · ${moneyLabel(total)} pending',style:Theme.of(context).textTheme.titleMedium),
            if(filter=='Renewals')const ShopText('Next 7 days · projected cycle starts, excluding future charges'),
          ]);
          if(index>entries.length)return entries.isEmpty?const ListTile(title:ShopText('No matching bills')):const SizedBox.shrink();
          final r=entries[index-1];
          void open(int tab)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>BillDetailScreen(billNo:r.id,initialTab:tab)));
          final color=r.amount<=0?p.positive:(r.age??0)>7?p.danger:(r.age??0)>0?Colors.deepOrange:r.age==0?p.warning:p.accent;
          return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            ShopText("${r.bill['name']} · #${r.id}",style:Theme.of(context).textTheme.titleMedium),
            ShopText("${r.bill['place']??''}  ${r.bill['mobile']??''}"),
            ShopText("${moneyLabel(r.amount)} · ${(r.age??0)>0?'${r.age} days overdue':r.status}",style:TextStyle(color:color,fontWeight:FontWeight.bold)),
            if(r.dueDate.isNotEmpty)ShopText('Oldest unpaid cycle · ${r.dueDate}'),
            if(r.renewal.isNotEmpty)ShopText('Next cycle · ${r.renewal}',style:TextStyle(color:p.accent)),
            Wrap(spacing:6,children:[
              TextButton(onPressed:()=>open(0),child:const ShopText('View bill')),
              TextButton(onPressed:()=>open(2),child:ShopText('${r.outside} pcs out')),
              if(r.amount>0)FilledButton(onPressed:()=>open(3),child:const ShopText('Receive payment')),
              if(r.phone.length>=10)...[
                IconButton(tooltip:'Call',onPressed:()=>contact(r,false),icon:const Icon(Icons.call_outlined)),
                if(r.amount>0)TextButton(onPressed:()=>contact(r,true),child:const ShopText('WhatsApp')),
              ],
            ]),
          ])));
        })));
  }
}

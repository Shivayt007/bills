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
    final reminderRows=active.map((b)=><String,dynamic>{
      'billNo':'${b['bill_no']}','name':b['name']??'Customer',
      'start':b['start_date']??'','paid':b['total_paid'],
      'cycles':b['cycles'],
    }).toList();
    final categories=reminderCategories(reminderRows,
      DateTime.utc(today.year,today.month,today.day));
    final todayItems=categories['today']??[];
    final lateRows=(categories['pending']??[]).where((r)=>"${r['date']}".compareTo(dateKey(today))<0).toList()..sort((a,b)=>"${a['date']}".compareTo("${b['date']}"));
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
          Padding(padding:const EdgeInsets.all(16),child:Text(back?'Return to which bill?':'Issue on which bill?',style:Theme.of(sheet).textTheme.titleLarge)),
          if(active.isEmpty)const ListTile(title:Text('No open rental bills')),
          for(final b in active)ListTile(leading:const Icon(Icons.receipt_long_outlined),
            title:Text("${b['name']} · #${b['bill_no']}"),subtitle:Text("${b['place']??''}"),
            onTap:()=>Navigator.pop(sheet,"${b['bill_no']}")),
        ])));
      if(id!=null&&context.mounted)await Navigator.push(context,MaterialPageRoute(
        builder:(_)=>BillDetailScreen(billNo:id,initialTab:2,initialReturn:back)));
    }
    final p=AppPalette.of(context);
    void collections()=>showModalBottomSheet<void>(context:context,showDragHandle:true,
      builder:(sheet)=>SafeArea(child:ListView.builder(itemCount:unpaid.length+1,itemBuilder:(_,index){
        if(index==0)return ListTile(title:const Text('Pending collections'),subtitle:Text('${unpaid.length} open balances · ${moneyLabel(pending)}'));
        final bill=unpaid[index-1];
        return ListTile(title:Text("${bill['name']} · #${bill['bill_no']}"),
          subtitle:Text(moneyLabel(bill['pending']),style:TextStyle(color:p.danger,fontWeight:FontWeight.bold)),
          trailing:const Icon(Icons.chevron_right),onTap:(){
            Navigator.pop(sheet);
            Navigator.push(context,MaterialPageRoute(builder:(_)=>BillDetailScreen(billNo:"${bill['bill_no']}",initialTab:3)));
          });
      })));
    void openAlerts()=>Navigator.push(context,
      MaterialPageRoute(builder:(_)=>const NotificationsScreen()));
    return GlassBackdrop(child:Scaffold(backgroundColor:Colors.transparent,
      appBar:AppBar(backgroundColor:Colors.transparent,
        title:Row(children:[
          Container(width:38,height:38,alignment:Alignment.center,
            decoration:BoxDecoration(color:p.subtle,border:Border.all(color:p.accent),borderRadius:BorderRadius.circular(12)),
            child:Text('SA',style:TextStyle(color:p.accent,fontWeight:FontWeight.w700,fontSize:18))),
          const SizedBox(width:10),
          const Flexible(child:Text('S.A Traders',maxLines:1,overflow:TextOverflow.ellipsis)),
        ]),
        actions:[IconButton(tooltip:'Reports',icon:const Icon(Icons.insights_outlined),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ReportsScreen()))),
          IconButton(tooltip:'Notifications',onPressed:openAlerts,
          icon:const Icon(Icons.notifications_active_outlined))]),
      body:AppPageWidth(child:RefreshIndicator(onRefresh:() async {
        await ref.refresh(billsProvider.future);
      },child:ListView(key:const PageStorageKey('dashboard-scroll'),
        padding:const EdgeInsets.fromLTRB(16,8,16,110),children:[
          Text('Rental overview',style:Theme.of(context).textTheme.titleMedium),
          const SizedBox(height:12),
          InkWell(onTap:collections,child:MidnightBalance(label:'Outstanding',amount:moneyLabel(pending),
            footer:Wrap(spacing:12,runSpacing:4,children:[
              const Text('Collected today',style:TextStyle(color:Colors.white)),
              Text(moneyLabel(collected),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold)),
              Text('${unpaid.length} pending bills  ›',style:const TextStyle(color:Colors.white)),
            ]))),
          const SizedBox(height:20),
          Row(children:[
            _action(context,'New bill',Icons.note_add_outlined,onCreate??()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BillFormScreen()))),
            _action(context,'Receive',Icons.south_west_rounded,collections),
            _action(context,'Issue',Icons.send_outlined,()=>movement(false)),
            _action(context,'Return',Icons.undo_rounded,()=>movement(true)),
          ]),
          const SizedBox(height:18),
          GlassCard(onTap:openAlerts,padding:const EdgeInsets.all(16),child:Column(children:[
            Row(children:[const Expanded(child:Text('Due today')),Flexible(child:FittedBox(fit:BoxFit.scaleDown,
              child:Text(moneyLabel(dueToday),style:TextStyle(color:p.warning,fontWeight:FontWeight.bold))))]),
            const Divider(height:22),
            Wrap(spacing:12,children:[Text('${active.length} active bills'),Text('Received ${moneyLabel(paid)}')])
          ])),
          const SizedBox(height:12),
          const SectionTitle('Attention required'),
          if(lateRows.isEmpty&&todayItems.isEmpty)const Text('No overdue or due-today rentals'),
          for(final r in [...lateRows,...todayItems].take(4))ListTile(contentPadding:EdgeInsets.zero,title:Text("${r['name']} · #${r['billNo']}"),subtitle:Text("Due ${r['date']}"),trailing:Text(moneyLabel(r['balance'])),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>BillDetailScreen(billNo:"${r['billNo']}")))),
          ExpansionTile(key:const PageStorageKey('dashboard-stock'),title:const Text('Available stock'),children:[Consumer(builder:(_,ref,__)=>ref.watch(inventoryProvider).when(loading:()=>const LinearProgressIndicator(),error:(_,__)=>const Text('Stock unavailable'),data:(rows){
            final stock={for(final r in rows)r['item']:r['stock_qty']};
            return Column(children:[for(final s in materialCatalog)Builder(builder:(_){
              final out=active.fold<int>(0,(v,b)=>v+physical(b,s));
              final total=stock[s.key];
              return ListTile(title:Text(s.label),subtitle:Text('$out outside'),trailing:Text(total is num?'${total-out} available':'Stock unset'));
            })]);
          }))]),
          ExpansionTile(key:const PageStorageKey('dashboard-activity'),title:Text("Today's activity (${activity.length})"),children:[if(activity.isEmpty)const ListTile(title:Text('No activity today')),for(final item in activity)ListTile(title:Text(item))]),
          ExpansionTile(key:const PageStorageKey('dashboard-month'),title:Text('This month · ${moneyLabel(months.values.last)}'),children:[for(final m in months.entries)ListTile(title:Text('${m.key}   ${moneyLabel(m.value)}'),subtitle:LinearProgressIndicator(value:(m.value/peak).clamp(0.0,1.0).toDouble()))]),
          Row(children:[Expanded(child:Text('Recent Bills',
            style:Theme.of(context).textTheme.titleLarge)),
            TextButton(onPressed:()=>onNavigate(1),child:const Text('View all'))]),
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
      FittedBox(fit:BoxFit.scaleDown,child:Text(label,style:TextStyle(color:p.ink,fontSize:13,fontWeight:FontWeight.w700))),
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
            Text(display,maxLines:1,overflow:TextOverflow.ellipsis,
              style:Theme.of(context).textTheme.titleMedium),
            Text('Bill #${bill['bill_no']}',maxLines:1,overflow:TextOverflow.ellipsis,
              style:Theme.of(context).textTheme.bodySmall),
          ])),
          const SizedBox(width:6),
          Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
            Text(moneyLabel(pending),maxLines:1,
              style:TextStyle(fontWeight:FontWeight.w700,color:p.ink)),
            const SizedBox(height:4),
            GlassStatusChip(status:state),
          ]),
          const SizedBox(width:5),Icon(Icons.chevron_right,color:p.muted,size:18),
        ])));
  }
}

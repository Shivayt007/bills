import '../../../core/shop_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../billing/domain/billing_calculator.dart';
import '../../billing/presentation/bill_navigation.dart';
import '../domain/material_holdings.dart';
import 'material_holdings_table.dart';

final movementProvider=StreamProvider((ref)=>ref.watch(billingRepositoryProvider).watch('stock_movements'));

class InventoryScreen extends ConsumerStatefulWidget{const InventoryScreen({super.key});@override ConsumerState<InventoryScreen> createState()=>_InventoryScreenState();}
class _InventoryScreenState extends ConsumerState<InventoryScreen>{final fields=<String,TextEditingController>{};bool busy=false;
Map<String,Map<String,dynamic>>? baseline;
String reason='Stock count',query='',selected='';
@override void dispose(){for(final c in fields.values)c.dispose();super.dispose();}
@override Widget build(BuildContext context){final state=ref.watch(inventoryProvider);
if(state.hasError)return Center(child:TextButton(onPressed:()=>ref.invalidate(inventoryProvider),child:const ShopText('Retry inventory')));
if(!state.hasValue)return const Center(child:CircularProgressIndicator());
final inventory=state.requireValue;
baseline??={for(final x in inventory)'${x['item']}':x};
final movements=[...?ref.watch(movementProvider).asData?.value]..sort((a,b)=>'${b['at']}'.compareTo('${a['at']}'));
final map={for(final x in inventory)'${x['item']}':x};final bills=ref.watch(hydratedBillsProvider);final holdings=materialHoldings(bills);final rented=<String,int>{for(final s in materialCatalog)s.key:0};final rentedWood=<String,Map<String,int>>{for(final s in woodCatalog)s.key:{}};for(final b in bills.where((b)=>b['status']!='closed')){for(final s in materialCatalog)rented[s.key]=rented[s.key]!+(((b['balance_qty'] as Map?)?[s.key] as num?)?.toInt()??0);for(final s in woodCatalog){final w=(b['balance_wood'] as Map?)?[s.key] as Map? ?? {};for(final e in w.entries){rentedWood[s.key]![e.key]=(rentedWood[s.key]![e.key]??0)+(e.value as num).toInt();}}}final matches=holdings.where((row)=>
 "${row.customerName} ${row.billNo} ${row.bill['place']} ${row.bill['mobile']}".toLowerCase().contains(query)&&
 (selected.isEmpty||(row.quantities[selected]??0)>0)).toList();
 final alerts=<String>[];
 void check(String label,int? stock,int out){
   if(stock==null){if(out>0)alerts.add('$label · stock unknown');return;}
   final left=stock-out;
   if(left<0){alerts.add('$label · short by ${-left}');}
   else if(stock>0&&left*10<=stock){alerts.add('$label · $left available');}
 }
 for(final s in materialCatalog){check(s.label,(map[s.key]?['stock_qty'] as num?)?.toInt(),rented[s.key]!);}
 for(final s in woodCatalog){
   final sizes=map[s.key]?['stock_map'] as Map?;
   for(final key in {...?sizes?.keys,...rentedWood[s.key]!.keys}){
     check('${s.label} · $key ft',(sizes?[key] as num?)?.toInt(),rentedWood[s.key]![key]??0);
   }
 }
 return DefaultTabController(length:2,child:Scaffold(appBar:AppBar(title:const ShopText('Inventory'),bottom:const TabBar(tabs:[Tab(text:'On rent'),Tab(text:'Stock')])),body:TabBarView(children:[
ListView(padding:const EdgeInsets.fromLTRB(14,14,14,100),children:[const ShopText('Materials with customers',style:TextStyle(fontSize:17,fontWeight:FontWeight.w800)),const SizedBox(height:6),ShopText('${matches.length} of ${holdings.length} open bills'),
 const SizedBox(height:12),
 TextField(onChanged:(v)=>setState(()=>query=v.trim().toLowerCase()),decoration:const InputDecoration(isDense:true,prefixIcon:Icon(Icons.search),hintText:'Customer, mobile, site or bill')),
 SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
 for(final entry in {'':'All',for(final spec in materialCatalog)spec.key:spec.label}.entries)
 Padding(padding:const EdgeInsets.only(right:6),child:ChoiceChip(showCheckmark:false,label:ShopText(entry.value),selected:selected==entry.key,onSelected:(_)=>setState(()=>selected=entry.key)))
 ])),
 if(matches.isEmpty)const ListTile(title:ShopText('No matching bills'))else MaterialHoldingsTable(rows:matches,showCustomer:true,onOpenBill:(id)=>openBill(context,id)), ]),ListView(padding:const EdgeInsets.fromLTRB(14,14,14,100),children:[
 if(alerts.isNotEmpty)Card(child:ExpansionTile(key:const PageStorageKey('stock-alerts'),initiallyExpanded:true,leading:const Icon(Icons.warning_amber_rounded),
 title:ShopText('Stock alerts (${alerts.length})'),subtitle:const ShopText('10% or less available, short or uncounted'),
 children:[for(final alert in alerts)ListTile(dense:true,title:ShopText(alert))])),
 const ShopText('Material stock',style:TextStyle(fontSize:17,fontWeight:FontWeight.w800)),const SizedBox(height:12),...materialCatalog.map((s){final stock=((map[s.key]?['stock_qty'] as num?)?.toInt()??0);final ctrl=fields.putIfAbsent(s.key,()=>TextEditingController(text:'$stock'));return Card(margin:const EdgeInsets.only(bottom:9),child:Padding(padding:const EdgeInsets.all(14),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[ShopText(s.label,style:const TextStyle(fontWeight:FontWeight.w700)),ShopText('${rented[s.key]} on rent · ${stock-rented[s.key]!} available',style:TextStyle(color:AppPalette.of(context).muted,fontSize:12))])),SizedBox(width:96,child:TextField(controller:ctrl,keyboardType:TextInputType.number,textAlign:TextAlign.end,decoration:const InputDecoration(label:ShopText('Stock'))))])));}),const SectionTitle('Wood stock'),...woodCatalog.map((s){final raw=map[s.key]?['stock_map'] as Map? ?? {};final text=woodToText(Map<String,int>.from(raw.map((k,v)=>MapEntry('$k',(v as num).toInt()))));final ctrl=fields.putIfAbsent(s.key,()=>TextEditingController(text:text=='0'?'':text));final out=woodToText(rentedWood[s.key]);return Card(margin:const EdgeInsets.only(bottom:9),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[ShopText(s.label,style:const TextStyle(fontWeight:FontWeight.w700)),ShopText('On rent: $out',style:TextStyle(color:AppPalette.of(context).muted,fontSize:12)),const SizedBox(height:8),TextField(controller:ctrl,decoration:const InputDecoration(label:ShopText('Total sizes and pieces'),hintText:'8×20+10×10'))])));}),const SizedBox(height:12),DropdownButtonFormField<String>(initialValue:reason,decoration:const InputDecoration(label:ShopText('Adjustment reason')),
 items:[for(final r in ['Stock count','Purchase','Damage','Loss','Repair'])DropdownMenuItem(value:r,child:ShopText(r))],
 onChanged:(v)=>setState(()=>reason=v!)),
 const SizedBox(height:12),FilledButton.icon(onPressed:busy?null:save,icon:const Icon(Icons.save_outlined),label:ShopText(busy?'Saving…':'Save inventory')),
 TextButton(onPressed:busy?null:(){for(final f in fields.values){f.dispose();}fields.clear();setState(()=>baseline=null);ref.invalidate(inventoryProvider);},child:const ShopText('Discard edits and reload')),
 const SectionTitle('Recent stock adjustments'),
 for(final m in movements.take(50))ListTile(title:ShopText("${m['label']} · ${m['reason']}"),
 subtitle:ShopText("${m['from']} → ${m['to']} · ${displayDate(m['date'])}"))])])));}

Future<void> save()async{
 setState(()=>busy=true);
 try{
   final repo=ref.read(billingRepositoryProvider);
   final ops=<({String store,Map<String,dynamic> data,Map<String,dynamic>? before})>[];
   for(final spec in [...materialCatalog,...woodCatalog]){
     final old=baseline![spec.key];
     final text=fields[spec.key]!.text.trim();
     final wood=woodCatalog.contains(spec);
     final n=int.tryParse(text);
     if(!wood&&(n==null||n<0))throw FormatException('Invalid quantity for ${spec.label}');
     if(wood&&text.isNotEmpty&&text!='0'&&(!validWoodEntry(text)||parseWoodSizes(text).isEmpty))throw FormatException('Invalid sizes for ${spec.label}');
     final from=wood?woodToText(Map<String,int>.from(old?['stock_map']??{})):'${old?['stock_qty']??0}';
     final to=wood?woodToText(parseWoodSizes(text)):'$n';
     if(from==to)continue;
     ops.add((store:'inventory',before:old,data:{...?old,'item':spec.key,if(wood)'stock_map':parseWoodSizes(text) else 'stock_qty':n}));
     ops.add((store:'stock_movements',before:null,data:{'id':repo.firestore.collection('stock_movements').doc().id,
       'label':spec.label,'reason':reason,'from':from,'to':to,'date':dateKey(shopDay()),
       'at':DateTime.now().toUtc().toIso8601String(),'by':ref.read(authRepositoryProvider).currentUser?.email}));
   }
   if(ops.isEmpty)return;
   await repo.checkedBatch(ops);
   for(final op in ops.where((x)=>x.store=='inventory')){baseline![op.data['item']]=op.data;}
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:ShopText('Inventory saved')));
 }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Save failed: $e')));}
 finally{if(mounted)setState(()=>busy=false);}
}
}

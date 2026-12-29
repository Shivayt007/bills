import 'package:flutter/material.dart';
import '../../features/billing/domain/billing_calculator.dart';
import '../constants.dart';
import 'common.dart';
import 'records.dart';

class EntrySteps extends StatefulWidget{
 const EntrySteps({super.key,required this.title,required this.fields,required this.details,required this.save,required this.saving,this.custom=false});
 final String title;
 final Map<String,TextEditingController> fields;
 final List<Widget> details;
 final VoidCallback save;
 final bool saving,custom;
 @override State<EntrySteps> createState()=>_EntryStepsState();
}
class _EntryStepsState extends State<EntrySteps>{
 int step=0;
 final form=GlobalKey<FormState>();
 String qtyKey(MaterialSpec s)=>widget.custom?s.quantityField:'qty_${s.key}';
 String value(String k)=>widget.fields[k]!.text.trim();
 Widget input(String k,String label,{bool wood=false,bool rate=false})=>TextFormField(
 controller:widget.fields[k],keyboardType:wood?TextInputType.text:TextInputType.numberWithOptions(decimal:rate),
 decoration:InputDecoration(labelText:label,isDense:true,hintText:wood?'6*7+7*5':null),
 validator:(raw){
 final v=raw!.trim();
 if(wood)return validWoodEntry(v)?null:'Use 6*7+7*5';
 if(v.isEmpty)return null;
 final n=rate?double.tryParse(v):int.tryParse(v);
 return n!=null&&n.isFinite&&n>=0?null:'Invalid';
 });
 void move(int delta){
 if(delta>0&&step==1&&!form.currentState!.validate())return;
 FocusScope.of(context).unfocus();
 setState(()=>step+=delta);
 }
 @override Widget build(BuildContext context){
 final custom=widget.custom;
 final name=value(custom?'name':'customer_name');
 return PopScope(canPop:step==0,onPopInvokedWithResult:(popped,_){if(!popped&&step>0&&!widget.saving)move(-1);},
 child:Scaffold(appBar:AppBar(title:Text('New ${widget.title}')),
 body:ListView(key:ValueKey(step),padding:const EdgeInsets.fromLTRB(16,6,16,22),children:[
 Row(children:[for(int i=0;i<3;i++)Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),child:LinearProgressIndicator(value:i<=step?1:0,borderRadius:BorderRadius.circular(4))))]),
 const SizedBox(height:10),
 Text("Step ${step+1} of 3   ·   ${['Details','Materials','Review'][step]}",style:Theme.of(context).textTheme.titleSmall),
 if(step==0)...widget.details,
 if(step==1)Form(key:form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
 const SectionTitle('Equipment'),
 for(final s in materialCatalog)Padding(padding:const EdgeInsets.only(bottom:14),child:Row(children:[
 Expanded(child:Text(s.label,style:const TextStyle(fontWeight:FontWeight.w600))),
 if(!custom)IconButton(onPressed:(){final n=int.tryParse(value(qtyKey(s)))??0;if(n>0)widget.fields[qtyKey(s)]!.text='${n-1}';},icon:const Icon(Icons.remove_circle_outline)),
 Expanded(child:input(qtyKey(s),'Qty')),
 if(!custom)IconButton(onPressed:()=>widget.fields[qtyKey(s)]!.text='${(int.tryParse(value(qtyKey(s)))??0)+1}',icon:const Icon(Icons.add_circle_outline)),
 if(custom)...[const SizedBox(width:8),Expanded(child:input(s.rateField,'Rate ₹',rate:true))]
 ])),
 const SectionTitle('Wood & runner'),
 const Text('Length × pieces, e.g. 6*7+7*5 = 77 ft'),
 for(final s in woodCatalog)Padding(padding:const EdgeInsets.only(top:14),child:Row(children:[
 Expanded(flex:3,child:input(s.key,s.label,wood:true)),
 if(custom)...[const SizedBox(width:8),Expanded(flex:2,child:input(s.rateField,'₹ / ft',rate:true))]
 ]))
 ])),
 if(step==2)...[
 SectionTitle(name.isEmpty?'Customer':name),
 for(final k in ['date','mobile','place','trip_no','vehicle_no','driver_name','note'])if(widget.fields.containsKey(k)&&value(k).isNotEmpty)DetailLine(k.replaceAll('_',' ').toUpperCase(),value(k)),
 const SectionTitle('Materials'),
 for(final s in materialCatalog)if((int.tryParse(value(qtyKey(s)))??0)>0)DetailLine(s.label,value(qtyKey(s))),
 for(final s in woodCatalog)if(parseWoodSizes(value(s.key)).isNotEmpty)DetailLine(s.label,value(s.key)),
 if(custom)reviewTotal()
 ]
 ]),
 bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:FilledButton(onPressed:widget.saving?null:step==2?widget.save:()=>move(1),child:Text(widget.saving?'Saving…':step==2?'Save ${widget.title}':step==1?'Review':'Continue'))))));
 }
 Widget reviewTotal(){
 final b=<String,dynamic>{for(final k in widget.fields.keys)k:num.tryParse(value(k))??0};
 for(final s in [...materialCatalog,...woodCatalog]){b[s.rateField]=double.tryParse(value(s.rateField))??s.defaultRate;}
 for(final s in woodCatalog){b[s.key]=value(s.key);}
 for(final k in ['transport_up_trips','transport_down_trips']){b[k]=int.tryParse(value(k))??0;}
 final rent=calculateRent(billQuantities(b),parseBillWood(b),b).rentTotal;
 final total=customBillTotal(b);
 return Column(children:[const Divider(),DetailLine('Rent × 2',moneyLabel(2*rent)),DetailLine('Transport & handling',moneyLabel(moneyRound(total-2*rent))),DetailLine('Grand total',moneyLabel(total))]);
 }
}

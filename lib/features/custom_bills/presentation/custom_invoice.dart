import '../../../core/shop_language.dart';
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants.dart';
import '../../../core/widgets/common.dart';
import '../../billing/domain/billing_calculator.dart';

class CustomInvoice extends StatefulWidget {
 const CustomInvoice({super.key,required this.bill,required this.paid});
 final Map<String,dynamic> bill;
 final double paid;
 @override State<CustomInvoice> createState()=>_CustomInvoiceState();
}
class _CustomInvoiceState extends State<CustomInvoice>{
 final capture=GlobalKey();
 bool busy=false;
 Future<void> share()async{
   setState(()=>busy=true);
   try{
     await WidgetsBinding.instance.endOfFrame;
     if(!mounted)return;
     final target=capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
     final scale=math.min(1440/target.size.width,6000/target.size.height);
     final image=await target.toImage(pixelRatio:scale);
     final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
     image.dispose();
     if(bytes==null)throw StateError('Image unavailable');
     final number="${widget.bill['bill_no']}".replaceAll(RegExp('[^A-Za-z0-9_-]'),'_');
     await SharePlus.instance.share(ShareParams(files:[XFile.fromData(bytes.buffer.asUint8List(),mimeType:'image/png')],
       fileNameOverrides:['SA-Custom-$number.png']));
   }catch(_){
     if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:ShopText('Could not share invoice. Please try again.')));
   }finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context){
   LanguageUpdates.watch(context); final b={...widget.bill,"name":billPerson(widget.bill,Output.invoice),"place":billPerson(widget.bill,Output.invoice,site:true)};
   final rent=calculateRent(billQuantities(b),parseBillWood(b),b);
   final charges=customCharges(b);
   final balance=moneyRound(charges['Grand total']!-widget.paid);
   const ink=Color(0xff172944),gold=Color(0xff946221);
   final raw=b['date']??b['created_at'];
   final created=DateTime.tryParse('$raw');
   Widget line(String label,String value,{bool bold=false})=>Padding(
     padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[
       Expanded(flex:6,child:ShopText(label,style:TextStyle(fontWeight:bold?FontWeight.w800:FontWeight.w500))),
       Expanded(flex:5,child:FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerRight,child:ShopText(value,style:TextStyle(fontSize:bold?16:14,fontWeight:bold?FontWeight.w800:FontWeight.w600))))]));
   Widget heading(String label)=>Padding(padding:const EdgeInsets.only(top:15,bottom:6),child:ShopText(label,style:const TextStyle(color:gold,fontSize:11,fontWeight:FontWeight.w800,letterSpacing:1.3)));
   return Scaffold(appBar:AppBar(title:const ShopText('Custom invoice'),actions:[editNames(context,widget.bill)]),
     bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:FilledButton.icon(onPressed:busy?null:share,icon:const Icon(Icons.share_outlined),label:ShopText(busy?'Preparing…':'Share image')))),
     body:SingleChildScrollView(padding:const EdgeInsets.all(10),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:560),
       child:LanguageScope(Output.invoice,child:RepaintBoundary(key:capture,child:Container(color:Colors.white,padding:const EdgeInsets.all(16),
         child:DefaultTextStyle(style:const TextStyle(color:ink,fontSize:13,height:1.35),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           const ShopText(businessName,style:TextStyle(fontSize:24,fontWeight:FontWeight.w900)),
           const ShopText('Scaffolding & construction materials',style:TextStyle(color:gold,fontWeight:FontWeight.bold)),
           const SizedBox(height:5),const ShopText('$businessAddress\n$businessPhones',style:TextStyle(fontSize:11)),
           const Divider(color:gold,height:24,thickness:1.5),
           line('CUSTOM INVOICE',"#${b['bill_no']}",bold:true),
           if(raw!=null)line('Bill date',displayDate(created!=null&&created.isUtc?shopDay(created):raw)),
           heading('BILL TO'),
           ShopText("${b['name']??'Customer'}",style:const TextStyle(fontSize:17,fontWeight:FontWeight.w800)),
           ShopText([b['mobile'],b['place']].where((e)=>e!=null&&'$e'.isNotEmpty).join(' · ')),
           heading('ITEMS  /  QUANTITY × RATE'),
           for(final item in [...rent.materialLines,...rent.woodLines])
             if((item['qty']??item['pieces'])>0)
               line("${item['label']}\n${item['qty']??item['total_feet']} ${item['qty']==null?'ft':'pcs'} × ${moneyLabel(item['rate'])}",moneyLabel(item['amount'])),
           const Divider(color:ink),
           for(final e in charges.entries)line(e.key,moneyLabel(e.value),bold:e.key=='Grand total'),
           line('Paid',moneyLabel(widget.paid)),
           Container(color:const Color(0xffedf1f8),padding:const EdgeInsets.all(9),child:line(balance<0?'Credit':'Balance due',moneyLabel(balance.abs()),bold:true)),
           const SizedBox(height:32),const ShopText('For S.A Traders',textAlign:TextAlign.right,style:TextStyle(fontWeight:FontWeight.bold))
         ])))))))));
 }
}

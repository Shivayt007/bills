import '../shop_language.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class RecordSearch extends StatelessWidget {
 const RecordSearch(this.filter,this.change,this.search,{super.key});
 final int filter;
 final ValueChanged<int> change;
 final ValueChanged<String> search;
 @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.fromLTRB(16,8,16,8),child:Column(children:[
 TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Name, mobile, site or bill',isDense:true),onChanged:(v)=>search(v.trim().toLowerCase())),
 const SizedBox(height:12),
 SizedBox(width:double.infinity,child:SegmentedButton<int>(showSelectedIcon:false,segments:const [
 ButtonSegment(value:0,label:ShopText('All')),ButtonSegment(value:1,label:ShopText('Due')),ButtonSegment(value:2,label:ShopText('Settled'))],
 selected:{filter},onSelectionChanged:(s)=>change(s.first)))
 ]));
}
class AccountRow extends StatelessWidget{
 const AccountRow(this.name,this.note,this.amount,this.status,this.tap,{super.key,this.settled=false});
 final String name,note,amount,status;
 final VoidCallback tap;
 final bool settled;
 @override Widget build(BuildContext context){
 final p=AppPalette.of(context);
 return Material(color:p.surface,child:InkWell(onTap:tap,child:Container(
 decoration:BoxDecoration(border:Border(bottom:BorderSide(color:p.border))),
 padding:const EdgeInsets.symmetric(vertical:15,horizontal:12),child:Row(children:[
 CircleAvatar(radius:19,backgroundColor:p.accent.withAlpha(26),child:ShopText(name.trim().isEmpty?'?':name.trim().characters.first.toUpperCase(),style:TextStyle(color:p.accent,fontWeight:FontWeight.bold))),
 const SizedBox(width:10),
 Expanded(flex:6,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 ShopText(name,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w700)),
 const SizedBox(height:4),ShopText(note,style:TextStyle(fontSize:12,color:p.muted))])),
 const SizedBox(width:6),
 Expanded(flex:5,child:Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
 FittedBox(fit:BoxFit.scaleDown,child:ShopText(amount,style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold))),
 const SizedBox(height:4),ShopText(status,style:TextStyle(fontSize:12,color:settled?p.positive:p.danger,fontWeight:FontWeight.w600))])),
 Icon(Icons.chevron_right,size:18,color:p.muted)
 ]))));
 }
}
class DetailLine extends StatelessWidget{
 const DetailLine(this.label,this.value,{super.key});
 final String label,value;
 @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Row(children:[
 Expanded(child:ShopText(label)),const SizedBox(width:8),Expanded(child:ShopText(value,textAlign:TextAlign.end,style:const TextStyle(fontWeight:FontWeight.bold)))]));
}
class AccountAction extends StatelessWidget{
 const AccountAction(this.icon,this.label,this.tap,{super.key});
 final IconData icon;
 final String label;
 final VoidCallback tap;
 @override Widget build(BuildContext context)=>Expanded(child:InkWell(onTap:tap,child:Column(children:[
 CircleAvatar(radius:23,backgroundColor:AppPalette.of(context).accent.withAlpha(26),child:Icon(icon,color:AppPalette.of(context).accent)),
 const SizedBox(height:6),ShopText(label,textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.w600,fontSize:12))])));
}

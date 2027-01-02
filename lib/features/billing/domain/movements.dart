import '../../../core/constants.dart';
import 'billing_calculator.dart';

class Movement{
 Movement(this.date,this.kind,this.qty,this.size,this.order);
 final String date,kind,size;
 final int qty,order;
}
List<Movement> movements(Map<String,dynamic> b,MaterialSpec s){
 final rows=<Movement>[];
 final wood=woodCatalog.contains(s);
 void add(Object? date,String kind,Object? raw){
 final counts=raw is Map?raw:{'':raw};
 for(final e in counts.entries){
 final n=int.tryParse('${e.value}')??0;
 if(n!=0)rows.add(Movement('${date??''}',kind,kind=='Return'?-n:n,'${e.key}',rows.length));
 }
 }
 add(b['start_date'],'Initial',wood?parseWoodSizes(b[s.key]):billQuantities(b)[s.key]);
 for(final field in ['additional_history','return_history']){
 for(final r in (b[field] as List? ?? const []).whereType<Map>()){
 add(r['date'],field=='return_history'?'Return':'Additional',r[wood?'wood':'items']?[s.key]);
 }}
 rows.sort((a,b){final n=a.date.compareTo(b.date);return n==0?a.order.compareTo(b.order):n;});
 return rows;
}
int physical(Map<String,dynamic> b,MaterialSpec s)=>movements(b,s).fold<int>(0,(n,m)=>n+m.qty);

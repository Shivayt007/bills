import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import 'billing/domain/billing_calculator.dart';
import 'column_box/data/column_box_repository.dart';

typedef BookRow=Map<String,dynamic>;
String contactDigits(Object? value){
 final d='${value??''}'.replaceAll(RegExp(r'\D'),'');
 return d;
}
double amountOf(Object? v)=>double.tryParse('$v')??0;
double sumField(Iterable<Map> rows,String field)=>moneyRound(rows.fold<double>(0,(v,b)=>v+amountOf(b[field])));
List<BookRow> entriesOf(Object? value)=>[for(final row in (value as List? ?? const []).whereType<Map>())Map<String,dynamic>.from(row)];
BookRow shopEntry(BookRow b){
 final total=customBillTotal(b),paid=sumField(entriesOf(b['payments']),'amount');
 return {...b,'kind':'Shop','total_due':total,'total_paid':paid,'pending':moneyRound((total-paid).clamp(0,double.infinity))};
}
final bookProvider=Provider((ref)=> <BookRow>[
 for(final b in ref.watch(hydratedBillsProvider)){...b,'kind':'Rental'},
 for(final b in ref.watch(customBillsProvider).asData?.value??<BookRow>[])if(b['converted_to_professional']!=true)shopEntry(b),
 for(final b in ref.watch(columnBoxBillsProvider).asData?.value??[])<String,dynamic>{
 'kind':'Box','id':b.id,'bill_no':b.invoiceNo,'place':b.place,'name':b.customerName,'mobile':b.phone,
 'total_due':b.grandTotal,'total_paid':moneyRound(b.advancePaid+b.amountPaid),'pending':b.balanceDue,
 'boxAdvance':b.advancePaid,'status':b.status,'created_at':b.createdAt}
]);
List<BookRow> paymentBook(Iterable<BookRow> rows){
 final list=<BookRow>[for(final b in rows)for(final p in entriesOf(b['payments']))
 {...p,'kind':b['kind'],'isCustom':b['kind']=='Shop','bill_no':b['bill_no'],'name':b['name'],'mobile':b['mobile'],'payment_date':p['payment_date']??p['date']}];
 return list..sort((a,b)=>"${b['payment_date']??''}".compareTo("${a['payment_date']??''}"));
}
double heldDeposit(Iterable<BookRow> bills)=>sumField(bills.where((b)=>b['kind']=='Rental'&&b['status']!='closed'&&b['settlement']==null),'advance_locked');

/// Allocate in whole paise. The caller supplies rows in the displayed order.
List<int> suggestedSplit(int received,List<({String key,int due,int capacity})> lines){
 final remaining=<String,int>{};
 var left=received;
 return [for(final row in lines) (() {
   final limit=remaining.putIfAbsent(row.key,()=>row.due);
   final take=left.clamp(0,row.capacity).clamp(0,limit).toInt();
   remaining[row.key]=limit-take;
   left-=take;
   return take;
 })()];
}

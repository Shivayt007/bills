import 'package:flutter_test/flutter_test.dart';
import '../lib/features/customer_book.dart';

void main(){
 test('Bill caps apply across several cycles without losing spare paise',(){
 expect(suggestedSplit(20001,[
 (key:'r1',due:10001,capacity:7000),(key:'r1',due:10001,capacity:7000),
 (key:'s1',due:20000,capacity:20000)]),[7000,3001,10000]);
 });
 test('Ledger separates held deposits, settled deposits and custom charges',(){
 final rows=<BookRow>[
 {'kind':'Rental','advance_locked':1200,'pending':50,'payments':[{'amount':10,'date':'2026-02-01'}]},
 {'kind':'Rental','advance_locked':900,'status':'closed','pending':0},
 shopEntry({'jackey_qty':2,'payments':[{'amount':60,'payment_date':'2026-03-01'}]})
 ];
 expect(heldDeposit(rows),1200);
 expect(sumField(rows,'pending'),250);
 expect(paymentBook(rows).first['amount'],60);
 expect(sumField(paymentBook(rows),'amount'),70);
 });
}

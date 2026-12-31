import 'package:flutter_test/flutter_test.dart';
import '../lib/features/notifications/data/reminder_service.dart';
import '../lib/features/billing/domain/movements.dart';
import '../lib/core/constants.dart';
void main(){
 test('Incoming credit only, excluding bank balance',(){
 expect(creditAmount('Kotak','INR 1,200.00 credited. Avl Bal Rs. 8,000'),1200);
 expect(creditAmount('Paytm','Received ₹250.'),250);
 expect(creditAmount('Paytm','You paid ₹250'),isNull);
 expect(creditAmount('Kotak','Received ₹30 and ₹90'),isNull);
 });
 test('Physical stock includes returns before next cycle',(){
 final b=<String,dynamic>{'jackey_qty':150,'start_date':'2026-01-01','additional_history':[{'date':'2026-01-15','items':{'jackey':30}}],'return_history':[{'date':'2026-01-10','items':{'jackey':50},'effective_from_cycle':2}]};
 expect(physical(b,materialCatalog.first),130);
 expect(movements(b,materialCatalog.first).map((m)=>m.qty),[150,-50,30]);
 });
}

import '../lib/features/notifications/data/receipt_import.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/features/notifications/data/reminder_service.dart';
import '../lib/features/billing/domain/movements.dart';
import '../lib/core/constants.dart';
void main(){
 test('Paytm title, account body and promotional alerts',(){
   expect(creditAmount('Paytm','Received ₹1700 from Customer Deposited in your Kotak Mahindra Bank - 0000 on 01 January at 9:21 AM'),1700);
   expect(creditAmount('Paytm','Received ₹200 cashback offer'),isNull);
 });
 test('CSV ignores debits, repeats, invalid dates and matched references',(){
   final result=reconcile('Date,Credit,Reference,Narration\n01/01/2027,"1,700.00",123456789001,"Test, receipt"\n01/01/2027,1700,123456789001,again\n01/01/2027,,123456789002,debit\n01/01/2027,50,123456789003,known\n31/02/2027,100,123456789004,bad',[{'reference':'123456789003'}]);
   expect(result.rows.single['amount'],1700);
   expect(result.skipped,2);
   expect(result.matched,2);
   final r=result.rows.single;
   expect(possibleMatch(r,{...r,'reference':'','id':'bank'}),isTrue);
   expect(possibleMatch(r,{...r,'reference':'111111111111','id':'bank'}),isFalse);
 });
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

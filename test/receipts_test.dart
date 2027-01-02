import 'package:flutter_test/flutter_test.dart';
import '../lib/features/receipts.dart';

void main(){
  test('Rent, payable and customer credit reconcile in paise',(){
    expect(splitCredit(2500000,2000000,500000,false),0);
    expect(splitCredit(2500000,2000000,499999,true),1);
    expect(()=>splitCredit(2500000,2000000,500001,true),throwsFormatException);
    expect(()=>splitCredit(2500000,2000000,0,false),throwsFormatException);
  });
  test('One transfer across two cycles counts once, excluding payable from rent',(){
    final payments=[
      {'receipt_key':'r','amount':8000,'cycle_index':1,'payment_date':'2027-01-01'},
      {'receipt_key':'r','amount':12000,'cycle_index':4,'payment_date':'2027-01-01'},
      {'amount':5000,'payment_date':'2026-10-01'},
    ];
    final rows=receiptRows(payments,{'r':{'amount':25000,'payable':{'amount':5000,'name':'Example'}}});
    expect(rows.length,2);
    expect(rows.last['received'],2500000);
    expect(rows.last['applied'],2000000);
    expect(rows.last['held'],500000);
    expect(rows.last['other'],0);
    expect(rows.first['date'],'2026-10-01');
  });
  test('Paid and void records do not inflate dashboard',(){
    final docs=<Map<String,dynamic>>[
      for(final state in ['pending','paid','void'])
        {'value':{'kind':'split_payment_receipt','status':state=='void'?'void':'active',
          'payable':{'amount':5000,'status':state=='paid'?'paid':'pending'}}},
    ];
    expect(pendingPayables(payableRecords(docs)),5000);
  });
}
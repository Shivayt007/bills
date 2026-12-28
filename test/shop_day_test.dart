import 'package:flutter_test/flutter_test.dart';
import '../lib/features/billing/domain/billing_calculator.dart';
import '../lib/core/widgets/common.dart';

void main(){
  test('Shop day changes at midnight IST',(){
    expect(shopDay(DateTime.utc(2026,12,31,18,29)),DateTime.utc(2026,12,31));
    expect(shopDay(DateTime.utc(2026,12,31,18,30)),DateTime.utc(2027,1,1));
    expect(moneyLabel(125000.50),'₹1,25,000.50');
  });
  test('Settlement requires both wood and metal to be returned',(){
    final b=<String,dynamic>{'jackey_qty':1,'runner':'8×2','start_date':'2026-01-01'};
    bool out()=>hasOutstandingStock(hydrateRentalBill(b,today:DateTime.utc(2026,1,2)));
    expect(out(),isTrue);
    b['return_history']=[{'items':{'jackey':1},'effective_from_cycle':2}];
    expect(out(),isTrue);
    b['return_history']=[{'items':{'jackey':1},'wood':{'runner':{'8':2}},'effective_from_cycle':2}];
    expect(out(),isFalse);
  });
}

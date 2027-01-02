import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../lib/core/shop_language.dart';
void main(){
  testWidgets('Independent language choices preserve English and numbers',(tester)async{
    SharedPreferences.setMockInitialValues({});
    await languages.load();
    await tester.pumpWidget(MaterialApp(home:LanguageUpdates(child:const Column(children:[
      ShopText('Shutters'),LanguageScope(Output.invoice,child:ShopText('Staging'))]))));
    expect(find.text('Shutters'),findsOneWidget);
    await languages.set(Output.app,Lang.tamil);
    await tester.pump();
    expect(find.text('ஷட்டர்கள்'),findsOneWidget);
    expect(find.text('Staging'),findsOneWidget);
    await languages.set(Output.invoice,Lang.both);
    await tester.pump();
    expect(find.text('Staging / ஸ்டேஜிங்'),findsOneWidget);
    expect(tr('₹12,345.67'),'₹12,345.67');
    expect(tr('Shutters',Output.receipt),'Shutters');
    final saved=ShopLanguages();
    await saved.load();
    expect(saved.mode(Output.invoice),Lang.both);
    expect(suggestTamil('Madurai Veeran'),'மதுரை வீரன்');
  });
}

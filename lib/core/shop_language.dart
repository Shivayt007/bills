import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:convert';
import 'shop_words.dart';

enum Output {app,invoice,receipt,reminder}
enum Lang {english,tamil,both}
class ShopLanguages extends ChangeNotifier {
  SharedPreferences? prefs;
  Lang mode(Output out){
    final i=prefs?.getInt('language.${out.name}')??0;
    return Lang.values[i.clamp(0,out==Output.app?1:2)];
  }
  Future<void> load()async{prefs=await SharedPreferences.getInstance();}
  Future<void> set(Output out,Lang lang)async{
    await prefs!.setInt('language.${out.name}',lang.index);
    notifyListeners();
  }
  String key(String name,String place)=>'ta.${FirebaseAuth.instance.currentUser?.uid}.${jsonEncode([name,place])}';
  String alias(String name,String place,bool site,{bool draft=false}){
    final raw=site?place:name;
    if(prefs==null)return raw;
    final value=prefs!.getStringList(key(name,place));
    if(value!=null && value.length==2 && value[site?1:0].isNotEmpty)return value[site?1:0];
    return draft?suggestTamil(raw):raw;
  }
  Future<void> edit(BuildContext context,String name,String place)async{
    var a=alias(name,place,false,draft:true),b=alias(name,place,true,draft:true);
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('தமிழ் / Tamil'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Check spelling before saving. On this device only.\nஎழுத்தைச் சரிபார்க்கவும். இந்தச் சாதனத்தில் மட்டும்.'),
        const SizedBox(height:14),Text(name),TextFormField(initialValue:a,onChanged:(s)=>a=s,decoration:const InputDecoration(labelText:'பெயர்')),
        if(place.isNotEmpty)...[const SizedBox(height:12),Text(place),TextFormField(initialValue:b,onChanged:(s)=>b=s,decoration:const InputDecoration(labelText:'இடம்'))],
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const ShopText('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const ShopText('Save'))]));
    if(ok==true){
      await prefs!.setStringList(key(name,place),[a.trim(),b.trim()]);
      notifyListeners();
    }
  }
}
final languages=ShopLanguages();

String suggestTamil(String raw){
  const names={'thanjavur':'தஞ்சாவூர்','chennai':'சென்னை','madurai':'மதுரை','veeran':'வீரன்','suriya':'சூர்யா','medavakkam':'மேடவாக்கம்','manivakkam':'மணிவாக்கம்'};
  const cs={'ng':'ங','nj':'ஞ','zh':'ழ','th':'த','ch':'ச','sh':'ஷ','dh':'த','k':'க','g':'க','s':'ச','t':'ட','d':'ட','n':'ன','p':'ப','b':'ப','m':'ம','y':'ய','r':'ர','l':'ல','v':'வ','w':'வ','h':'ஹ','j':'ஜ','c':'க'};
  const vowels={'aa':'ஆா','ee':'ஈீ','oo':'ஊூ','ai':'ஐை','au':'ஔௌ','a':'அ','i':'இி','u':'உு','e':'எெ','o':'ஒொ'};
  return raw.replaceAllMapped(RegExp('[a-zA-Z]+'),(m){
    var word=m[0]!.toLowerCase(),out='';
    if(names.containsKey(word))return names[word]!;
    while(word.isNotEmpty){
      final c=cs.keys.where((s)=>word.startsWith(s)).firstOrNull;
      if(c!=null){out+=c=='n'&&out.isEmpty?'ந':cs[c]!;word=word.substring(c.length);}
      final v=vowels.keys.where((s)=>word.startsWith(s)).firstOrNull;
      if(v!=null){out+=c==null?vowels[v]![0]:vowels[v]!.substring(1);word=word.substring(v.length);}
      else if(c!=null){out+='்';}else{return m[0]!;}
    }
    return out;
  });
}
class LanguageScope extends InheritedWidget {
  const LanguageScope(this.output,{super.key,required super.child});
  final Output output;
  static Output of(BuildContext c)=>c.dependOnInheritedWidgetOfExactType<LanguageScope>()?.output??Output.app;
  @override bool updateShouldNotify(LanguageScope old)=>output!=old.output;
}
String bilingual(String en,String ta,Lang lang,{String separator=' / '})=>
  lang==Lang.english||en==ta?en:lang==Lang.tamil?ta:'$en$separator$ta';
String tr(String en,[Output out=Output.app])=>bilingual(en,tamilLabel(en),languages.mode(out));
String person(String name,String place,Output out,{bool site=false}){
  final original=site?place:name;
  if(languages.mode(out)==Lang.english)return original;
  return bilingual(original,languages.alias(name,place,site),languages.mode(out));
}
class ShopText extends Text {
  const ShopText(String value,{super.key,super.style,super.textAlign,super.overflow,super.maxLines,super.softWrap,super.textDirection,super.textScaler,super.semanticsLabel,super.strutStyle,super.locale}):super(value);
  @override Widget build(BuildContext context){
    LanguageUpdates.watch(context);
    final value=tr(data!,LanguageScope.of(context));
    if(value==data)return super.build(context);
    return Text(value,style:style,textAlign:textAlign,overflow:overflow,maxLines:maxLines,softWrap:softWrap,textDirection:textDirection,textScaler:textScaler,semanticsLabel:semanticsLabel,strutStyle:strutStyle,locale:locale);
  }
}
class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key});
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:languages,builder:(context,_)=>Scaffold(
    appBar:AppBar(title:const Text('Language / மொழி')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      for(final out in Output.values)Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(const ['App / செயலி','Invoices / பில்கள்','Payment receipts / ரசீதுகள்','WhatsApp / நினைவூட்டல்'][out.index],style:Theme.of(context).textTheme.titleMedium),
        DropdownButton<Lang>(isExpanded:true,value:languages.mode(out),items:[
          for(final v in Lang.values)if(out!=Output.app||v!=Lang.both)DropdownMenuItem(value:v,child:Text(const ['English','தமிழ்','Both / இரண்டும்'][v.index]))
        ],onChanged:(v){if(v!=null)languages.set(out,v);})
      ]))),
      const Text('English records stay unchanged. Use the translate icon on an invoice to review names.\nஆங்கிலப் பதிவுகள் மாறாது. பில்லில் பெயரைச் சரிபார்க்க மொழிபெயர்ப்பு ஐகானைத் தொடவும்.'),
    ])));
}

class LanguageUpdates extends InheritedNotifier<ShopLanguages>{
  LanguageUpdates({super.key,required super.child}):super(notifier:languages);
  static void watch(BuildContext context){context.dependOnInheritedWidgetOfExactType<LanguageUpdates>();}
}
String billPerson(Map b,Output out,{bool site=false})=>person("${b['name']??'Customer'}","${b['place']??''}",out,site:site);
Widget editNames(BuildContext context,Map b)=>IconButton(icon:const Icon(Icons.translate),tooltip:'தமிழ் / Tamil',
  onPressed:()=>languages.edit(context,"${b['name']??'Customer'}","${b['place']??''}"));

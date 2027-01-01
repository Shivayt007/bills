import 'package:intl/intl.dart';

typedef Receipt = Map<String,dynamic>;

bool possibleMatch(Receipt a,Receipt b){
  if(a['id']==b['id'] || a['amount']!=b['amount'])return false;
  final x=a['reference']??'',y=b['reference']??'';
  if(x!=''&&y!='')return x==y;
  final gap=((a['receivedAt'] as int)-(b['receivedAt'] as int)).abs();
  if(a['source']=='Statement'||b['source']=='Statement')return gap<86400000;
  final payer=RegExp(r'\bfrom\s+([\w.]+)',caseSensitive:false);
  final first=payer.firstMatch(a['text'].toString())?.group(1)?.toLowerCase();
  final second=payer.firstMatch(b['text'].toString())?.group(1)?.toLowerCase();
  return gap<=600000 || (first!=null && first==second && gap<=3600000);
}

List<String> _fields(String line){
  final fields=<String>[];
  final value=StringBuffer();
  bool quoted=false;
  for(int i=0;i<line.length;i++){
    final ch=line[i];
    if(ch=='"'){
      if(quoted && i+1<line.length && line[i+1]=='"'){value.write('"');i++;}
      else {quoted=!quoted;}
    } else if(ch==','&&!quoted){
      fields.add(value.toString().trim());
      value.clear();
    } else {value.write(ch);}
  }
  if(quoted)throw const FormatException('Use a CSV with one transaction per line.');
  return [...fields,value.toString().trim()];
}

({List<Receipt> rows,int skipped,int matched}) reconcile(String csv,List<Receipt> prior){
  final lines=csv.replaceFirst('\uFEFF','').split(RegExp(r'\r?\n')).where((v)=>v.trim().isNotEmpty).toList();
  if(lines.isEmpty || lines.length>5001)throw const FormatException('Select a CSV with 1–5000 transactions.');
  final headers=_fields(lines.first).map((s)=>s.toLowerCase().replaceAll(RegExp('[^a-z]'), '')).toList();
  int column(List<String> names)=>headers.indexWhere(names.contains);
  final date=column(['date','transactiondate','txndate','valuedate']);
  final credit=column(['credit','creditamount','deposit','depositamount','creditinr','depositcr']);
  final reference=column(['reference','referenceno','utr','upiref','upireference','refno','transactionid','chqrefno']);
  final note=column(['description','narration','particulars','remarks']);
  if([date,credit,reference].contains(-1))throw const FormatException('Required headers: Date, Credit, Reference. Optional: Narration.');
  final seen={for(final r in prior) if((r['reference']??'')!='') r['reference'].toString().toUpperCase()};
  final rows=<Receipt>[];
  int skipped=0,matched=0;
  for(final line in lines.skip(1)){
    final cells=_fields(line);
    if(cells.length!=headers.length){skipped++;continue;}
    final ref=cells[reference].toUpperCase();
    final raw=cells[credit].replaceAll(RegExp(r'[₹, ]'),'');
    DateTime? day;
    for(final format in ['dd/MM/yyyy','dd-MM-yyyy','yyyy-MM-dd']){
      try{day=DateFormat(format,'en_US').parseStrict(cells[date]);break;}on FormatException{continue;}
    }
    if(day==null || !RegExp(r'^[A-Z0-9_-]{6,40}$').hasMatch(ref) ||
       !RegExp(r'^\d{1,9}(\.\d{1,2})?$').hasMatch(raw) || double.parse(raw)<=0){
      skipped++;continue;
    }
    if(!seen.add(ref)){matched++;continue;}
    rows.add({'id':'csv-$ref','source':'Statement','amount':double.parse(raw),
      'receivedAt':day.millisecondsSinceEpoch,'reference':ref,
      'text':note<0?'Bank credit':cells[note].takeText()});
  }
  return (rows:rows,skipped:skipped,matched:matched);
}

extension on String {
  String takeText()=>length>140?substring(0,140):this;
}

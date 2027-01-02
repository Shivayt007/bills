import '../../../core/shop_language.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants.dart';
import '../../../core/widgets/common.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/movements.dart';

class MaterialReport {
  MaterialReport(this.bill) {
    final entries = <({String date, String label, String kind, int qty})>[];
    for (final spec in [...materialCatalog, ...woodCatalog]) {
      final events = movements(bill, spec);
      if (events.isEmpty) continue;
      var issued = 0, back = 0;
      for (final event in events) {
        final qty = event.qty.abs();
        if (event.kind == 'Return') {
          back += qty;
        } else {
          issued += qty;
        }
        final size = event.size.isEmpty ? '' : ' (${event.size} ft)';
        entries.add((date:event.date, label:'${spec.label}$size', kind:event.kind, qty:qty));
      }
      sent += issued;
      returned += back;
      summary.add([spec.label, '$issued', '$back', '${issued-back}']);
    }
    entries.sort((a,b) => b.date.compareTo(a.date));
    for (final e in entries) {
      final day = e.date.isEmpty ? 'Unknown' : displayDate(e.date);
      if (e.kind == 'Return') {
        returns.add([day,e.label,'${e.qty}']);
      } else {
        deliveries.add([day,e.label,e.kind == 'Initial' ? 'First' : 'Added','${e.qty}']);
      }
    }
  }

  final Map<String,dynamic> bill;
  int sent = 0, returned = 0;
  int get outside => sent - returned;
  final summary = <List<String>>[];
  final returns = <List<String>>[];
  final deliveries = <List<String>>[];
  List<String> get totals => ['Total','$sent','$returned','$outside'];
  static const headings = ['Material','Sent','Returned','At site'];
  static const returnHead = ['Date returned','Material','Qty'];
  static const deliveryHead = ['Date sent','Material','Type','Qty'];

  Future<Uint8List> pdf() async {
    final doc = pw.Document();
    const navy = PdfColor.fromInt(0xff102648);
    final sections = [
      ('Material summary', headings, [...summary,totals]),
      ('Return history',returnHead,returns),
      ('Delivery history',deliveryHead,deliveries),
    ];
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      header: (ctx)=>pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.stretch,children:[
        pw.Text('S.A TRADERS',style:pw.TextStyle(fontSize:20,fontWeight:pw.FontWeight.bold,color:navy)),
        pw.Text('Scaffolding & Centring Rentals'),
        pw.Divider(),
        pw.Text('Material statement',style:pw.TextStyle(fontSize:19,fontWeight:pw.FontWeight.bold)),
        pw.Text("Bill #${bill['bill_no']}   |   ${bill['name']??''}   |   ${bill['place']??''}"),
        pw.SizedBox(height:10),
        pw.Container(color:navy,padding:const pw.EdgeInsets.all(10),
          child:pw.Text('Still at site: $outside pcs',style:pw.TextStyle(color:PdfColors.white,fontSize:16,fontWeight:pw.FontWeight.bold))),
      ]),
      footer:(ctx)=>pw.Text('Quantities in pieces    |    Page ${ctx.pageNumber} of ${ctx.pagesCount}'),
      build:(_)=>[
        for(final section in sections)...[
          pw.SizedBox(height:16),
          pw.Text(section.$1,style:pw.TextStyle(fontSize:15,color:navy,fontWeight:pw.FontWeight.bold)),
          pw.SizedBox(height:6),
          if(section.$3.isEmpty)pw.Text('No entries recorded')
          else pw.Table(
            defaultColumnWidth:const pw.FlexColumnWidth(),
            children:[
              for(final row in [section.$2,...section.$3])
                pw.TableRow(repeat:row==section.$2,decoration:pw.BoxDecoration(
                  color:row==section.$2?PdfColors.blue50:row.first=='Total'?PdfColors.teal50:PdfColors.white,
                  border:const pw.Border(bottom:pw.BorderSide(color:PdfColors.grey300,width:.5))),
                  children:[for(final cell in row.asMap().entries)
                    pw.Padding(padding:const pw.EdgeInsets.all(7),child:pw.Text(cell.value,
                      textAlign:cell.key==row.length-1 || (section.$2==headings && cell.key>0)?pw.TextAlign.right:pw.TextAlign.left,
                      style:pw.TextStyle(fontWeight:row==section.$2||row.first=='Total'?pw.FontWeight.bold:pw.FontWeight.normal)))])
            ]),
        ],
      ]));
    return doc.save();
  }
}

class BillMaterialStatement extends StatefulWidget {
  const BillMaterialStatement(this.bill,{super.key});
  final Map<String,dynamic> bill;
  @override State<BillMaterialStatement> createState()=>_StatementState();
}

class _StatementState extends State<BillMaterialStatement> {
  bool returns=true, busy=false;
  Future<void> share(MaterialReport data) async {
    final choice=await showModalBottomSheet<String>(context:context,showDragHandle:true,
      builder:(sheet)=>SafeArea(child:Wrap(children:[
        for(final item in [('Share PDF',Icons.picture_as_pdf_outlined),('Share image',Icons.image_outlined),('Print',Icons.print_outlined)])
          ListTile(leading:Icon(item.$2),title:ShopText(item.$1),onTap:()=>Navigator.pop(sheet,item.$1)),
      ])));
    if(choice==null||!mounted)return;
    setState(()=>busy=true);
    try{
      final bytes=await data.pdf();
      final name="Materials-${data.bill['bill_no']}";
      if(choice=='Print'){
        await Printing.layoutPdf(onLayout:(_)=>bytes);
      }else if(choice=='Share PDF'){
        await Printing.sharePdf(bytes:bytes,filename:'$name.pdf');
      }else{
        final files=<XFile>[];
        await for(final page in Printing.raster(bytes,dpi:150)){
          files.add(XFile.fromData(await page.toPng(),mimeType:'image/png',name:'$name-${files.length+1}.png'));
        }
        await SharePlus.instance.share(ShareParams(files:files));
      }
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText('Could not export statement: $e')));
    }finally{if(mounted)setState(()=>busy=false);}
  }

  Widget grid(List<String> header,List<List<String>> rows,{List<String>? total}){
    final p=AppPalette.of(context);
    final summary=total!=null;
    final widths=summary?[34,16,28,22]:header.length==3?[42,41,17]:[34,31,21,14];
    return Table(columnWidths:{for(final e in widths.asMap().entries)e.key:FlexColumnWidth(e.value.toDouble())},
      defaultVerticalAlignment:TableCellVerticalAlignment.middle,
      border:TableBorder(horizontalInside:BorderSide(color:p.border)),
      children:[
        for(final row in [header,...rows,if(total!=null)total])
          TableRow(decoration:BoxDecoration(color:row==header?p.accent.withAlpha(25):row==total?p.positive.withAlpha(28):p.surface),
            children:[for(final e in row.asMap().entries)
              Builder(builder:(_){
                final numeric=summary?e.key>0:e.key==row.length-1;
                final cell=ShopText(e.value,textAlign:numeric?TextAlign.right:TextAlign.left,
                  style:TextStyle(fontSize:row==header?13:14,
                    fontWeight:row==header||row==total||e.key==row.length-1?FontWeight.w700:FontWeight.w500,
                    color:row==header?p.muted:summary&&e.key==2?p.positive:p.ink));
                return Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:11),
                  child:numeric||row==header?FittedBox(fit:BoxFit.scaleDown,
                    alignment:numeric?Alignment.centerRight:Alignment.centerLeft,child:cell):cell);
              })]),
      ]);
  }

  @override Widget build(BuildContext context){
    final data=MaterialReport(widget.bill);
    final p=AppPalette.of(context);
    final rows=returns?data.returns:data.deliveries;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(padding:const EdgeInsets.all(16),
        decoration:BoxDecoration(color:const Color(0xff142d52),borderRadius:BorderRadius.circular(16)),
        child:Row(children:[
          const Expanded(child:ShopText('Still at site',style:TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w600))),
          Flexible(child:FittedBox(fit:BoxFit.scaleDown,child:ShopText('${data.outside} pcs',
            style:const TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.bold)))),
        ])),
      const SizedBox(height:14),
      ClipRRect(borderRadius:BorderRadius.circular(12),child:grid(MaterialReport.headings,data.summary,total:data.totals)),
      const SizedBox(height:16),
      Row(children:[
        for(final option in [true,false])...[
          if(!option)const SizedBox(width:8),
          Expanded(child:Semantics(selected:returns==option,child:FilledButton.tonal(
            style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:6),
              backgroundColor:returns==option?p.accent:p.subtle,
              foregroundColor:returns==option?Theme.of(context).colorScheme.onPrimary:p.ink),
            onPressed:()=>setState(()=>returns=option),
            child:FittedBox(fit:BoxFit.scaleDown,child:ShopText(option?'Returns':'Deliveries'))))),
        ],
      ]),
      const SizedBox(height:10),
      if(rows.isEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:16),
        child:ShopText(returns?'No returns recorded':'No deliveries recorded',textAlign:TextAlign.center))
      else ClipRRect(borderRadius:BorderRadius.circular(12),child:grid(returns?MaterialReport.returnHead:MaterialReport.deliveryHead,rows)),
      const SizedBox(height:12),
      FilledButton.icon(onPressed:busy?null:()=>share(data),icon:const Icon(Icons.ios_share),
        label:ShopText(busy?'Preparing…':'Share statement')),
    ]);
  }
}

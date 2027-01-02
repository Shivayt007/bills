import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// Flutter shapes Tamil glyphs before embedding the rendered sheet.
Future<Uint8List> paperPdf(GlobalKey key)async{
  await WidgetsBinding.instance.endOfFrame;
  final boundary=key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final scale=math.min(1500/boundary.size.width,8000/boundary.size.height);
  final image=await boundary.toImage(pixelRatio:scale);
  try{
    final png=await image.toByteData(format:ui.ImageByteFormat.png);
    final pdf=pw.Document();
    final sheet=pw.MemoryImage(png!.buffer.asUint8List());
    final width=PdfPageFormat.a4.width;
    final height=math.max(PdfPageFormat.a4.height,48+image.height*(width-48)/image.width);
    pdf.addPage(pw.Page(pageFormat:PdfPageFormat(width,height),margin:const pw.EdgeInsets.all(23),
      build:(_)=>pw.Align(alignment:pw.Alignment.topCenter,child:pw.Image(sheet,fit:pw.BoxFit.contain))));
    return pdf.save();
  }finally{image.dispose();}
}
